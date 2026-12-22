#include "FormulaCarPawn.h"
#include "FormulaRaceProgressComponent.h"
#include "FormulaEngineAudioComponent.h"
#include "Camera/CameraComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Components/BoxComponent.h"
#include "Engine/StaticMesh.h"
#include "GameFramework/SpringArmComponent.h"
#include "Components/InputComponent.h"
#include "Engine/World.h"
#include "CollisionQueryParams.h"

AFormulaCarPawn::AFormulaCarPawn()
{
    PrimaryActorTick.bCanEverTick = true;

    ChassisCollider = CreateDefaultSubobject<UBoxComponent>(TEXT("ChassisCollider"));
    SetRootComponent(ChassisCollider);
    ChassisCollider->SetBoxExtent(FVector(215.0f, 92.0f, 48.0f));
    ChassisCollider->SetSimulatePhysics(true);
    ChassisCollider->SetLinearDamping(0.035f);
    ChassisCollider->SetAngularDamping(0.75f);
    ChassisCollider->SetCollisionProfileName(TEXT("PhysicsActor"));
    ChassisCollider->SetNotifyRigidBodyCollision(true);

    VehicleBody = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("VehicleVisual"));
    VehicleBody->SetupAttachment(ChassisCollider);
    VehicleBody->SetCollisionEnabled(ECollisionEnabled::NoCollision);

    RaceProgress = CreateDefaultSubobject<UFormulaRaceProgressComponent>(TEXT("RaceProgress"));
    EngineAudioDynamics = CreateDefaultSubobject<UFormulaEngineAudioComponent>(TEXT("EngineAudioDynamics"));

    CameraBoom = CreateDefaultSubobject<USpringArmComponent>(TEXT("ChaseCameraBoom"));
    CameraBoom->SetupAttachment(ChassisCollider);
    CameraBoom->TargetArmLength = 720.0f;
    CameraBoom->SetRelativeLocation(FVector(0.0f, 0.0f, 190.0f));
    CameraBoom->SetRelativeRotation(FRotator(-10.0f, 0.0f, 0.0f));
    CameraBoom->bEnableCameraLag = true;
    CameraBoom->CameraLagSpeed = 7.0f;
    CameraBoom->bEnableCameraRotationLag = true;
    CameraBoom->CameraRotationLagSpeed = 8.0f;

    FollowCamera = CreateDefaultSubobject<UCameraComponent>(TEXT("ChaseCamera"));
    FollowCamera->SetupAttachment(CameraBoom, USpringArmComponent::SocketName);
    FollowCamera->SetFieldOfView(86.0f);

    WheelAnchors = {
        FVector(155.0f, -82.0f, -12.0f),
        FVector(155.0f,  82.0f, -12.0f),
        FVector(-150.0f, -82.0f, -12.0f),
        FVector(-150.0f,  82.0f, -12.0f)
    };
}

void AFormulaCarPawn::BeginPlay()
{
    Super::BeginPlay();
    if (ChassisCollider && ChassisCollider->IsSimulatingPhysics())
    {
        ChassisCollider->SetMassOverrideInKg(NAME_None, 798.0f, true);
        ChassisCollider->WakeAllRigidBodies();
    }
}

void AFormulaCarPawn::Tick(float DeltaSeconds)
{
    Super::Tick(DeltaSeconds);
    if (!ChassisCollider || !ChassisCollider->IsSimulatingPhysics() || DeltaSeconds <= SMALL_NUMBER)
        return;

    for (int32 WheelIndex = 0; WheelIndex < WheelAnchors.Num(); ++WheelIndex)
        SimulateWheel(WheelIndex, DeltaSeconds);

    const FVector Velocity = ChassisCollider->GetPhysicsLinearVelocity();
    const float Speed = Velocity.Size();

    // Aerodynamic load and drag are applied to the chassis centre of pressure.
    if (Speed > 100.0f)
    {
        const float SpeedSquared = Speed * Speed;
        const FVector AeroForce = -ChassisCollider->GetUpVector() *
            SpeedSquared * DownforceCoefficient * 0.001f;
        const FVector DragForce = -Velocity.GetSafeNormal() *
            SpeedSquared * DragCoefficient;
        ChassisCollider->AddForce(AeroForce + DragForce);
    }

    // Mild yaw damping prevents endless spin without cancelling normal rotation.
    const FVector AngularVelocity = ChassisCollider->GetPhysicsAngularVelocityInRadians();
    const float YawRate = FVector::DotProduct(AngularVelocity, ChassisCollider->GetUpVector());
    ChassisCollider->AddTorqueInRadians(-ChassisCollider->GetUpVector() * YawRate * 180000.0f);
}

void AFormulaCarPawn::SimulateWheel(int32 WheelIndex, float DeltaSeconds)
{
    if (!WheelAnchors.IsValidIndex(WheelIndex))
        return;

    const FVector Up = ChassisCollider->GetUpVector();
    const FVector Anchor = ChassisCollider->GetComponentTransform().TransformPosition(WheelAnchors[WheelIndex]);
    const FVector TraceEnd = Anchor - Up * (SuspensionRestLength + WheelRadius + 8.0f);

    FCollisionQueryParams QueryParams(SCENE_QUERY_STAT(FormulaWheelSuspension), false, this);
    FHitResult Hit;
    const bool bGrounded = GetWorld()->LineTraceSingleByChannel(
        Hit, Anchor, TraceEnd, ECC_Visibility, QueryParams);

    if (!bGrounded)
    {
        return;
    }

    const float SuspensionLength = FMath::Clamp(Hit.Distance - WheelRadius, 0.0f, SuspensionRestLength + 8.0f);
    const float Compression = FMath::Max(0.0f, SuspensionRestLength - SuspensionLength);
    const FVector PointVelocity = ChassisCollider->GetPhysicsLinearVelocityAtPoint(Hit.ImpactPoint);
    const float SuspensionVelocity = FVector::DotProduct(PointVelocity, Up);
    const float SpringForce = FMath::Max(0.0f,
        Compression * SuspensionSpringRate - SuspensionVelocity * SuspensionDamping);
    const FVector NormalForce = Hit.ImpactNormal * SpringForce;
    ChassisCollider->AddForceAtLocation(NormalForce, Hit.ImpactPoint);

    const bool bFrontAxle = WheelIndex < 2;
    const float SteeringAngle = bFrontAxle
        ? SteeringInput * MaximumSteeringAngle * (1.0f - HighSpeedSteeringReduction *
            FMath::Clamp(GetSpeedKPH() / 320.0f, 0.0f, 1.0f))
        : 0.0f;
    const FQuat SteerRotation(Up, FMath::DegreesToRadians(SteeringAngle));
    const FVector TireForward = SteerRotation.RotateVector(ChassisCollider->GetForwardVector()).GetSafeNormal();
    const FVector TireRight = FVector::CrossProduct(Up, TireForward).GetSafeNormal();

    const float ForwardSpeed = FVector::DotProduct(PointVelocity, TireForward);
    const float LateralSpeed = FVector::DotProduct(PointVelocity, TireRight);
    const float WheelLoad = SpringForce;
    const float FrictionLimit = WheelLoad * (bHandbrake && !bFrontAxle ? 0.75f : LateralGrip);

    // A damped brush-style approximation: lateral force rises with slip velocity,
    // then saturates at the available tyre grip instead of growing without limit.
    const float WheelMassShare = 798.0f / 4.0f;
    float LateralForce = FMath::Clamp(-LateralSpeed * WheelMassShare * 7.5f,
        -FrictionLimit, FrictionLimit);

    float LongitudinalForce = 0.0f;
    if (!bFrontAxle)
        LongitudinalForce += ThrottleInput * PeakDriveForce * 0.5f;
    if (BrakeInput > 0.0f || (bHandbrake && !bFrontAxle))
    {
        const float BrakeAmount = FMath::Max(BrakeInput, bHandbrake && !bFrontAxle ? 1.0f : 0.0f);
        LongitudinalForce -= FMath::Sign(ForwardSpeed) *
            PeakBrakeForce * BrakeAmount * (bFrontAxle ? 0.30f : 0.20f);
    }

    const float LongitudinalLimit = WheelLoad * LongitudinalGrip;
    LongitudinalForce = FMath::Clamp(LongitudinalForce, -LongitudinalLimit, LongitudinalLimit);
    const float CombinedForce = FMath::Sqrt(FMath::Square(LateralForce) + FMath::Square(LongitudinalForce));
    const float CombinedLimit = FMath::Max(1.0f, WheelLoad * FMath::Max(LateralGrip, LongitudinalGrip));
    if (CombinedForce > CombinedLimit)
    {
        const float Scale = CombinedLimit / CombinedForce;
        LateralForce *= Scale;
        LongitudinalForce *= Scale;
    }

    ChassisCollider->AddForceAtLocation(
        TireForward * LongitudinalForce + TireRight * LateralForce,
        Hit.ImpactPoint);
}

void AFormulaCarPawn::SetupPlayerInputComponent(UInputComponent* PlayerInputComponent)
{
    Super::SetupPlayerInputComponent(PlayerInputComponent);
    PlayerInputComponent->BindAxis(TEXT("Throttle"), this, &AFormulaCarPawn::ApplyThrottle);
    PlayerInputComponent->BindAxis(TEXT("Steer"), this, &AFormulaCarPawn::ApplySteering);
    PlayerInputComponent->BindAxis(TEXT("Brake"), this, &AFormulaCarPawn::ApplyBrake);
    PlayerInputComponent->BindAction(TEXT("Handbrake"), IE_Pressed, this, &AFormulaCarPawn::ApplyHandbrakePressed);
    PlayerInputComponent->BindAction(TEXT("Handbrake"), IE_Released, this, &AFormulaCarPawn::ApplyHandbrakeReleased);
}

void AFormulaCarPawn::ApplyThrottle(float Value) { SetThrottleInput(Value); }
void AFormulaCarPawn::ApplySteering(float Value) { SetSteeringInput(Value); }
void AFormulaCarPawn::ApplyBrake(float Value) { SetBrakeInput(Value); }
void AFormulaCarPawn::ApplyHandbrakePressed() { SetHandbrakeInput(true); }
void AFormulaCarPawn::ApplyHandbrakeReleased() { SetHandbrakeInput(false); }

void AFormulaCarPawn::SetVehicleMesh(UStaticMesh* Mesh)
{
    if (VehicleBody && Mesh)
        VehicleBody->SetStaticMesh(Mesh);
}

void AFormulaCarPawn::SetThrottleInput(float Value)
{
    ThrottleInput = FMath::Clamp(Value, 0.0f, 1.0f);
}

void AFormulaCarPawn::SetSteeringInput(float Value)
{
    SteeringInput = FMath::Clamp(Value, -1.0f, 1.0f);
}

void AFormulaCarPawn::SetBrakeInput(float Value)
{
    BrakeInput = FMath::Clamp(Value, 0.0f, 1.0f);
}

void AFormulaCarPawn::SetHandbrakeInput(bool bPressed)
{
    bHandbrake = bPressed;
}

float AFormulaCarPawn::GetSpeedKPH() const
{
    return ChassisCollider ? ChassisCollider->GetPhysicsLinearVelocity().Size() * 0.036f : 0.0f;
}
