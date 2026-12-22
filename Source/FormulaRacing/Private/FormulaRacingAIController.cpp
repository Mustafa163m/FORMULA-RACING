#include "FormulaRacingAIController.h"
#include "FormulaCarPawn.h"
#include "Components/SplineComponent.h"
#include "Kismet/GameplayStatics.h"

AFormulaRacingAIController::AFormulaRacingAIController()
{
    PrimaryActorTick.bCanEverTick = true;
}

void AFormulaRacingAIController::BeginPlay()
{
    Super::BeginPlay();
    FormulaCar = Cast<AFormulaCarPawn>(GetPawn());
    FindRacingLine();
}

void AFormulaRacingAIController::FindRacingLine()
{
    RacingLine = nullptr;
    if (RacingLineActorTag.IsNone() || !GetWorld())
        return;

    TArray<AActor*> TaggedActors;
    UGameplayStatics::GetAllActorsWithTag(GetWorld(), RacingLineActorTag, TaggedActors);
    for (AActor* Actor : TaggedActors)
    {
        if (Actor)
        {
            RacingLine = Actor->FindComponentByClass<USplineComponent>();
            if (RacingLine)
                return;
        }
    }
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
    if (!RacingLine)
        FindRacingLine();

    if (!Car || !RacingLine || RacingLine->GetNumberOfSplinePoints() < 2 || DeltaSeconds <= SMALL_NUMBER)
        return;

    const float TrackLength = RacingLine->GetSplineLength();
    if (TrackLength <= SMALL_NUMBER)
        return;

    const FVector Position = Car->GetActorLocation();
    const float InputKey = RacingLine->FindInputKeyClosestToWorldLocation(Position);
    const float CurrentDistance = RacingLine->GetDistanceAlongSplineAtSplineInputKey(InputKey);
    const float Speed = Car->GetSpeedKPH();

    const float LookAhead = BaseLookAheadCM + Speed * LookAheadPerSpeed;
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

    // Reduce target speed as the upcoming direction change becomes sharper.
    const float CurvatureDemand = FMath::Abs(HeadingError);
    const float CornerSpeed = MaximumSpeedKPH /
        (1.0f + CurvatureDemand * CornerSpeedSensitivity * 2.2f);
    const float TargetSpeed = FMath::Clamp(CornerSpeed, 95.0f, MaximumSpeedKPH);
    const float SpeedError = TargetSpeed - Speed;

    Car->SetThrottleInput(FMath::Clamp(SpeedError / 55.0f, 0.0f, 1.0f));
    Car->SetBrakeInput(FMath::Clamp(-SpeedError / 70.0f, 0.0f, 1.0f));
}
