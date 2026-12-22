#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "FormulaCheckpoint.generated.h"

class UBoxComponent;

/** A numbered race gate. Place one for each ordered sector and finish-line crossing. */
UCLASS()
class FORMULARACING_API AFormulaCheckpoint : public AActor
{
    GENERATED_BODY()

public:
    AFormulaCheckpoint();
    void SetCheckpointIndex(int32 Index) { CheckpointIndex = FMath::Max(0, Index); }
    void SetHalfWidth(float HalfWidth);

protected:
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Checkpoint")
    TObjectPtr<UBoxComponent> Trigger;

    UPROPERTY(EditInstanceOnly, BlueprintReadOnly, Category="Checkpoint", meta=(ClampMin="0"))
    int32 CheckpointIndex = 0;

    UFUNCTION()
    void HandleOverlap(UPrimitiveComponent* OverlappedComponent, AActor* OtherActor,
        UPrimitiveComponent* OtherComponent, int32 OtherBodyIndex, bool bFromSweep,
        const FHitResult& SweepResult);
};
