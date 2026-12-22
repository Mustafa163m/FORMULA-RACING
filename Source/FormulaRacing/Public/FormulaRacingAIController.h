#pragma once

#include "CoreMinimal.h"
#include "AIController.h"
#include "FormulaRacingAIController.generated.h"

class USplineComponent;
class AFormulaCarPawn;

/** Spline-following racing AI with speed-aware look-ahead and corner braking. */
UCLASS()
class FORMULARACING_API AFormulaRacingAIController : public AAIController
{
    GENERATED_BODY()

public:
    AFormulaRacingAIController();
    virtual void Tick(float DeltaSeconds) override;

protected:
    virtual void BeginPlay() override;

    /** Tag the circuit's centre-line spline actor with this name. */
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Racing AI")
    FName RacingLineActorTag = TEXT("RacingLine");

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Racing AI", meta=(ClampMin="80.0"))
    float MaximumSpeedKPH = 315.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Racing AI", meta=(ClampMin="100.0"))
    float BaseLookAheadCM = 650.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Racing AI", meta=(ClampMin="0.0"))
    float LookAheadPerSpeed = 0.75f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Racing AI", meta=(ClampMin="1.0"))
    float CornerSpeedSensitivity = 1.15f;

private:
    void FindRacingLine();
    TObjectPtr<USplineComponent> RacingLine;
    TWeakObjectPtr<AFormulaCarPawn> FormulaCar;
};
