#pragma once

#include "CoreMinimal.h"
#include "Components/ActorComponent.h"
#include "FormulaRaceProgressComponent.generated.h"

DECLARE_DYNAMIC_MULTICAST_DELEGATE_ThreeParams(FFormulaLapCompleted, int32, CompletedLap, float, LapTimeSeconds, float, BestLapSeconds);
DECLARE_DYNAMIC_MULTICAST_DELEGATE_OneParam(FFormulaRaceFinished, float, TotalRaceTimeSeconds);

/** Validates ordered sector gates and maintains race/lap timing for player and AI cars. */
UCLASS(ClassGroup=(Racing), meta=(BlueprintSpawnableComponent))
class FORMULARACING_API UFormulaRaceProgressComponent : public UActorComponent
{
    GENERATED_BODY()

public:
    UFormulaRaceProgressComponent();

    UFUNCTION(BlueprintCallable, Category="Race") void StartRace();
    UFUNCTION(BlueprintCallable, Category="Race") bool RegisterCheckpoint(int32 CheckpointIndex);
    UFUNCTION(BlueprintPure, Category="Race") int32 GetCurrentLap() const { return CurrentLap; }
    UFUNCTION(BlueprintPure, Category="Race") float GetCurrentLapTime() const { return CurrentLapTime; }
    UFUNCTION(BlueprintPure, Category="Race") float GetBestLapTime() const { return BestLapTime; }
    UFUNCTION(BlueprintPure, Category="Race") float GetTotalRaceTime() const { return TotalRaceTime; }
    UFUNCTION(BlueprintPure, Category="Race") bool IsFinished() const { return bFinished; }
    UFUNCTION(BlueprintPure, Category="Race") int32 GetRacePosition() const { return RacePosition; }
    void SetRacePosition(int32 Position) { RacePosition = FMath::Max(0, Position); }

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Race", meta=(ClampMin="1", ClampMax="99"))
    int32 TotalLaps = 5;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Race", meta=(ClampMin="1", ClampMax="64"))
    int32 CheckpointsPerLap = 3;

    UPROPERTY(BlueprintAssignable, Category="Race|Events")
    FFormulaLapCompleted OnLapCompleted;

    UPROPERTY(BlueprintAssignable, Category="Race|Events")
    FFormulaRaceFinished OnRaceFinished;

protected:
    virtual void BeginPlay() override;
    virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* ThisTickFunction) override;

private:
    int32 CurrentLap = 1;
    int32 ExpectedCheckpoint = 0;
    int32 RacePosition = 0;
    float CurrentLapTime = 0.0f;
    float TotalRaceTime = 0.0f;
    float BestLapTime = 0.0f;
    bool bRaceStarted = false;
    bool bFinished = false;
};
