#include "FormulaRaceProgressComponent.h"

UFormulaRaceProgressComponent::UFormulaRaceProgressComponent()
{
    PrimaryComponentTick.bCanEverTick = true;
}

void UFormulaRaceProgressComponent::BeginPlay()
{
    Super::BeginPlay();
}

void UFormulaRaceProgressComponent::TickComponent(
    float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* ThisTickFunction)
{
    Super::TickComponent(DeltaTime, TickType, ThisTickFunction);
    if (!bRaceStarted || bFinished || DeltaTime <= 0.0f)
        return;

    CurrentLapTime += DeltaTime;
    TotalRaceTime += DeltaTime;
}

void UFormulaRaceProgressComponent::StartRace()
{
    CurrentLap = 1;
    ExpectedCheckpoint = 0;
    RacePosition = 0;
    CurrentLapTime = 0.0f;
    TotalRaceTime = 0.0f;
    BestLapTime = 0.0f;
    bRaceStarted = true;
    bFinished = false;
}

bool UFormulaRaceProgressComponent::RegisterCheckpoint(int32 CheckpointIndex)
{
    if (!bRaceStarted || bFinished || CheckpointIndex != ExpectedCheckpoint ||
        CheckpointIndex < 0 || CheckpointIndex >= CheckpointsPerLap)
        return false;

    ++ExpectedCheckpoint;
    if (ExpectedCheckpoint < CheckpointsPerLap)
        return true;

    const float CompletedLapTime = CurrentLapTime;
    if (BestLapTime <= 0.0f || CompletedLapTime < BestLapTime)
        BestLapTime = CompletedLapTime;

    OnLapCompleted.Broadcast(CurrentLap, CompletedLapTime, BestLapTime);

    if (CurrentLap >= TotalLaps)
    {
        bFinished = true;
        bRaceStarted = false;
        OnRaceFinished.Broadcast(TotalRaceTime);
        return true;
    }

    ++CurrentLap;
    ExpectedCheckpoint = 0;
    CurrentLapTime = 0.0f;
    return true;
}
