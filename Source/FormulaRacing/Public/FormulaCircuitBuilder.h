#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "Components/SplineMeshComponent.h"
#include "FormulaCircuitBuilder.generated.h"

class USplineComponent;
class UStaticMesh;
class AFormulaCheckpoint;

/** Builds a closed race surface from a licensed modular track mesh along a centre-line spline. */
UCLASS()
class FORMULARACING_API AFormulaCircuitBuilder : public AActor
{
    GENERATED_BODY()

public:
    AFormulaCircuitBuilder();
    virtual void OnConstruction(const FTransform& Transform) override;
    virtual void Tick(float DeltaSeconds) override;
    virtual void BeginPlay() override;

    UFUNCTION(BlueprintPure, Category="Circuit")
    USplineComponent* GetRacingLine() const { return RacingLine; }
    UStaticMesh* GetCarBodyMesh() const { return CarBodyMesh; }
    int32 GetCheckpointCount() const { return CheckpointCount; }

protected:
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Circuit")
    TObjectPtr<USplineComponent> RacingLine;

    /** Assign a straight track module from the imported CC0 circuit kit. */
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Circuit|Meshes")
    TObjectPtr<UStaticMesh> TrackSegmentMesh;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Circuit|Meshes")
    TObjectPtr<UStaticMesh> CarBodyMesh;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Circuit|Meshes")
    TEnumAsByte<ESplineMeshAxis::Type> MeshForwardAxis = ESplineMeshAxis::X;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Circuit|Build")
    bool bGenerateTrackSurface = true;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Circuit|Build", meta=(ClampMin="500.0", ClampMax="5000.0"))
    float TrackMeshSegmentLength = 2000.0f;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Circuit|Race", meta=(ClampMin="1", ClampMax="12"))
    int32 CheckpointCount = 3;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Circuit|Race", meta=(ClampMin="100.0"))
    float CheckpointHalfWidth = 1200.0f;

private:
    void ClearGeneratedTrack();
    float PositionUpdateAccumulator = 0.0f;

    UPROPERTY(Transient)
    TArray<TObjectPtr<USplineMeshComponent>> GeneratedTrackMeshes;

    UPROPERTY(Transient)
    TArray<TObjectPtr<AFormulaCheckpoint>> GeneratedCheckpoints;
};
