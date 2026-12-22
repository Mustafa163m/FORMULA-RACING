#include "FormulaCircuitBuilder.h"
#include "FormulaCheckpoint.h"
#include "FormulaCarPawn.h"
#include "FormulaRaceProgressComponent.h"
#include "Kismet/GameplayStatics.h"
#include "Components/SplineComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"

AFormulaCircuitBuilder::AFormulaCircuitBuilder()
{
    PrimaryActorTick.bCanEverTick = true;
    RacingLine = CreateDefaultSubobject<USplineComponent>(TEXT("CircuitCentreLine"));
    SetRootComponent(RacingLine);
    RacingLine->SetClosedLoop(true);
    Tags.AddUnique(TEXT("RacingLine"));
}

void AFormulaCircuitBuilder::ClearGeneratedTrack()
{
    for (USplineMeshComponent* MeshComponent : GeneratedTrackMeshes)
    {
        if (IsValid(MeshComponent))
            MeshComponent->DestroyComponent();
    }
    GeneratedTrackMeshes.Reset();
}

void AFormulaCircuitBuilder::OnConstruction(const FTransform& Transform)
{
    Super::OnConstruction(Transform);
    ClearGeneratedTrack();

    if (!bGenerateTrackSurface || !TrackSegmentMesh || !RacingLine ||
        RacingLine->GetNumberOfSplinePoints() < 3)
        return;

    const float TrackLength = RacingLine->GetSplineLength();
    const int32 SegmentCount = FMath::Max(1, FMath::CeilToInt(
        TrackLength / FMath::Max(500.0f, TrackMeshSegmentLength)));

    for (int32 SegmentIndex = 0; SegmentIndex < SegmentCount; ++SegmentIndex)
    {
        const float StartDistance = TrackLength * static_cast<float>(SegmentIndex) / SegmentCount;
        const float EndDistance = TrackLength * static_cast<float>(SegmentIndex + 1) / SegmentCount;
        const FVector StartPosition = RacingLine->GetLocationAtDistanceAlongSpline(
            StartDistance, ESplineCoordinateSpace::Local);
        const FVector EndPosition = RacingLine->GetLocationAtDistanceAlongSpline(
            EndDistance, ESplineCoordinateSpace::Local);
        const FVector StartTangent = RacingLine->GetTangentAtDistanceAlongSpline(
            StartDistance, ESplineCoordinateSpace::Local);
        const FVector EndTangent = RacingLine->GetTangentAtDistanceAlongSpline(
            EndDistance, ESplineCoordinateSpace::Local);

        USplineMeshComponent* Segment = NewObject<USplineMeshComponent>(this);
        Segment->SetMobility(EComponentMobility::Static);
        Segment->SetupAttachment(RacingLine);
        Segment->SetStaticMesh(TrackSegmentMesh);
        Segment->SetForwardAxis(MeshForwardAxis, true);
        Segment->SetCollisionEnabled(ECollisionEnabled::QueryAndPhysics);
        Segment->SetCollisionProfileName(TEXT("BlockAll"));
        Segment->SetStartAndEnd(StartPosition, StartTangent, EndPosition, EndTangent, true);
        AddInstanceComponent(Segment);
        Segment->RegisterComponent();
        GeneratedTrackMeshes.Add(Segment);
    }
}

void AFormulaCircuitBuilder::Tick(float DeltaSeconds)
{
    Super::Tick(DeltaSeconds);
    PositionUpdateAccumulator += DeltaSeconds;
    if (PositionUpdateAccumulator < 0.20f || !RacingLine)
        return;

    PositionUpdateAccumulator = 0.0f;
    const float TrackLength = RacingLine->GetSplineLength();
    if (TrackLength <= SMALL_NUMBER)
        return;

    struct FCarRanking
    {
        AFormulaCarPawn* Car = nullptr;
        float ProgressScore = 0.0f;
    };

    TArray<AActor*> Actors;
    UGameplayStatics::GetAllActorsOfClass(this, AFormulaCarPawn::StaticClass(), Actors);
    TArray<FCarRanking> Rankings;
    Rankings.Reserve(Actors.Num());

    for (AActor* Actor : Actors)
    {
        AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(Actor);
        UFormulaRaceProgressComponent* Progress = Car ? Car->GetRaceProgress() : nullptr;
        if (!Car || !Progress)
            continue;

        const float InputKey = RacingLine->FindInputKeyClosestToWorldLocation(Car->GetActorLocation());
        const float DistanceOnLap = RacingLine->GetDistanceAlongSplineAtSplineInputKey(InputKey);
        float Score = static_cast<float>(Progress->GetCurrentLap() - 1) * TrackLength + DistanceOnLap;

        if (Progress->IsFinished())
            Score = static_cast<float>(Progress->TotalLaps + 1) * TrackLength -
                Progress->GetTotalRaceTime();

        Rankings.Add({Car, Score});
    }

    Rankings.Sort([](const FCarRanking& A, const FCarRanking& B)
    {
        return A.ProgressScore > B.ProgressScore;
    });

    for (int32 Index = 0; Index < Rankings.Num(); ++Index)
    {
        if (UFormulaRaceProgressComponent* Progress = Rankings[Index].Car->GetRaceProgress())
            Progress->SetRacePosition(Index + 1);
    }
}

void AFormulaCircuitBuilder::BeginPlay()
{
    Super::BeginPlay();

    if (!RacingLine || RacingLine->GetSplineLength() <= SMALL_NUMBER || CheckpointCount <= 0)
        return;

    for (AFormulaCheckpoint* Existing : GeneratedCheckpoints)
    {
        if (IsValid(Existing))
            Existing->Destroy();
    }
    GeneratedCheckpoints.Reset();

    TArray<AActor*> Cars;
    UGameplayStatics::GetAllActorsOfClass(this, AFormulaCarPawn::StaticClass(), Cars);
    for (AActor* Actor : Cars)
    {
        if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(Actor))
        {
            Car->SetVehicleMesh(CarBodyMesh);
            if (UFormulaRaceProgressComponent* Progress = Car->GetRaceProgress())
                Progress->CheckpointsPerLap = CheckpointCount;
        }
    }

    const float TrackLength = RacingLine->GetSplineLength();
    for (int32 Index = 0; Index < CheckpointCount; ++Index)
    {
        const float Distance = TrackLength * static_cast<float>(Index) /
            static_cast<float>(CheckpointCount);
        const FVector Location = RacingLine->GetLocationAtDistanceAlongSpline(
            Distance, ESplineCoordinateSpace::World);
        const FRotator Rotation = RacingLine->GetRotationAtDistanceAlongSpline(
            Distance, ESplineCoordinateSpace::World);

        FActorSpawnParameters SpawnParams;
        SpawnParams.Owner = this;
        SpawnParams.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
        AFormulaCheckpoint* Gate = GetWorld()->SpawnActor<AFormulaCheckpoint>(
            AFormulaCheckpoint::StaticClass(), Location, Rotation, SpawnParams);
        if (Gate)
        {
            Gate->SetCheckpointIndex(Index);
            Gate->SetHalfWidth(CheckpointHalfWidth);
            GeneratedCheckpoints.Add(Gate);
        }
    }
}
