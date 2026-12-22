#include "FormulaCarPawn.h"
#include "Camera/CameraComponent.h"
#include "Components/StaticMeshComponent.h"
#include "GameFramework/SpringArmComponent.h"
#include "Components/InputComponent.h"

AFormulaCarPawn::AFormulaCarPawn()
{
    PrimaryActorTick.bCanEverTick = true;
    VehicleBody = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("VehicleBody"));
    SetRootComponent(VehicleBody);
    VehicleBody->SetSimulatePhysics(true);
    VehicleBody->SetLinearDamping(0.12f);
    VehicleBody->SetAngularDamping(1.8f);

    CameraBoom = CreateDefaultSubobject<USpringArmComponent>(TEXT("CameraBoom"));
    CameraBoom->SetupAttachment(VehicleBody);
    CameraBoom->TargetArmLength = 650.0f;
    CameraBoom->SetRelativeLocation(FVector(0, 0, 160));
    CameraBoom->SetRelativeRotation(FRotator(-12, 0, 0));
    CameraBoom->bEnableCameraLag = true;
    CameraBoom->CameraLagSpeed = 5.0f;

    FollowCamera = CreateDefaultSubobject<UCameraComponent>(TEXT("FollowCamera"));
    FollowCamera->SetupAttachment(CameraBoom, USpringArmComponent::SocketName);
}
void AFormulaCarPawn::BeginPlay() { Super::BeginPlay(); }

void AFormulaCarPawn::Tick(float DeltaSeconds)
{
    Super::Tick(DeltaSeconds);
    if (!VehicleBody || !VehicleBody->IsSimulatingPhysics()) return;
    const FVector Velocity = VehicleBody->GetPhysicsLinearVelocity();
    const float Speed = Velocity.Size();

    if (!FMath::IsNearlyZero(ThrottleInput))
    {
        const float Force = ThrottleInput >= 0 ? EngineForce : BrakeForce;
        VehicleBody->AddForce(VehicleBody->GetForwardVector() * ThrottleInput * Force);
    }
    if (Speed > 100.0f && !FMath::IsNearlyZero(SteeringInput))
    {
        const float SpeedAlpha = FMath::Clamp(Speed / MaxSteeringSpeed, 0.15f, 1.0f);
        const float Stability = bHandbrake ? 0.35f : 1.0f;
        VehicleBody->AddTorqueInRadians(VehicleBody->GetUpVector() *
            SteeringInput * SteeringTorque * SpeedAlpha * Stability);
    }
    if (bHandbrake && Speed > 10.0f)
        VehicleBody->AddForce(-Velocity.GetSafeNormal() * BrakeForce * 0.65f);
    if (Speed > 500.0f)
        VehicleBody->AddForce(-VehicleBody->GetUpVector() * Speed * Speed * DownforceScale * 0.0008f);
}

void AFormulaCarPawn::SetupPlayerInputComponent(UInputComponent* PlayerInputComponent)
{
    Super::SetupPlayerInputComponent(PlayerInputComponent);
    PlayerInputComponent->BindAxis(TEXT("Throttle"), this, &AFormulaCarPawn::ApplyThrottle);
    PlayerInputComponent->BindAxis(TEXT("Steer"), this, &AFormulaCarPawn::ApplySteering);
    PlayerInputComponent->BindAction(TEXT("Handbrake"), IE_Pressed, this, &AFormulaCarPawn::ApplyHandbrakePressed);
    PlayerInputComponent->BindAction(TEXT("Handbrake"), IE_Released, this, &AFormulaCarPawn::ApplyHandbrakeReleased);
}
void AFormulaCarPawn::ApplyThrottle(float V) { SetThrottleInput(V); }
void AFormulaCarPawn::ApplySteering(float V) { SetSteeringInput(V); }
void AFormulaCarPawn::ApplyHandbrakePressed() { SetHandbrakeInput(true); }
void AFormulaCarPawn::ApplyHandbrakeReleased() { SetHandbrakeInput(false); }
void AFormulaCarPawn::SetThrottleInput(float V) { ThrottleInput = FMath::Clamp(V, -1.0f, 1.0f); }
void AFormulaCarPawn::SetSteeringInput(float V) { SteeringInput = FMath::Clamp(V, -1.0f, 1.0f); }
void AFormulaCarPawn::SetHandbrakeInput(bool bPressed) { bHandbrake = bPressed; }