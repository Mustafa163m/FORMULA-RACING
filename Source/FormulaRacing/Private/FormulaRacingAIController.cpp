#include "FormulaRacingAIController.h"
#include "FormulaCarPawn.h"
#include "Components/SplineComponent.h"
#include "GameFramework/Pawn.h"

AFormulaRacingAIController::AFormulaRacingAIController()
{
    PrimaryActorTick.bCanEverTick = true;
}

void AFormulaRacingAIController::BeginPlay()
{
    Super::BeginPlay();
    FormulaCar = Cast<AFormulaCarPawn>(GetPawn());
}

void AFormulaRacingAIController::Tick(float DeltaSeconds)
{
    Super::Tick(DeltaSeconds);

    AFormulaCarPawn* Car = FormulaCar.Get();
    if (!Car)
    {
        Car = Cast<AFormulaCarPawn>(GetPawn());
        FormulaCar = Car;
    }
    if (!Car || !RacingLine || RacingLine->GetNumberOfSplinePoints() < 2 || DeltaSeconds <= SMALL_NUMBER)
        return;

    const FVector Position = Car->GetActorLocation();
    const float InputKey = RacingLine->FindInputKeyClosestToWorldLocation(Position);
    const float CurrentDistance = RacingLine->GetDistanceAlongSplineAtSplineInputKey(InputKey);
    const float Speed = Car->GetSpeedKPH();

    const float LookAhead = BaseLookAheadCM + Speed * LookAheadPerSpeed;
    const float TrackLength = RacingLine->GetSplineLength();
    const float TargetDistance = FMath::Fmod(CurrentDistance + LookAhead, TrackLength);
    const FVector Target = RacingLine->GetLocationAtDistanceAlongSpline(TargetDistance, ESplineCoordinateSpace::World);
    const FVector ToTarget = (Target - Position).GetSafeNormal2D();

    const FVector Forward = Car->GetActorForwardVector().GetSafeNormal2D();
    const FVector Right = Car->GetActorRightVector().GetSafeNormal2D();
    const float HeadingError = FMath::Atan2(
        FVector::DotProduct(ToTarget, Right),
        FVector::DotProduct(ToTarget, Forward));

    const float Steering = FMath::Clamp(HeadingError / FMath::DegreesToRadians(32.0f), -1.0f, 1.0f);
    Car->SetSteeringInput(Steering);

    // Tight bends reduce the target speed before the car reaches the apex.
    const float CurvatureDemand = FMath::Abs(HeadingError);
    const float CornerSpeed = MaximumSpeedKPH /
        (1.0f + CurvatureDemand * CornerSpeedSensitivity * 2.2f);
    const float TargetSpeed = FMath::Clamp(CornerSpeed, 95.0f, MaximumSpeedKPH);
    const float SpeedError = TargetSpeed - Speed;

    const float Throttle = FMath::Clamp(SpeedError / 55.0f, 0.0f, 1.0f);
    const float Brake = FMath::Clamp(-SpeedError / 70.0f, 0.0f, 1.0f);
    Car->SetThrottleInput(Throttle);
    Car->SetBrakeInput(Brake);
}
