#pragma once

#include "CoreMinimal.h"
#include "Components/ActorComponent.h"
#include "FormulaEngineAudioComponent.generated.h"

class UAudioComponent;
class USoundBase;
class AFormulaCarPawn;

/** Telemetry-driven engine and tyre audio mixer. Assign licensed loop samples in the car Blueprint. */
UCLASS(ClassGroup=(Audio), meta=(BlueprintSpawnableComponent))
class FORMULARACING_API UFormulaEngineAudioComponent : public UActorComponent
{
    GENERATED_BODY()

public:
    UFormulaEngineAudioComponent();
    virtual void BeginPlay() override;
    virtual void TickComponent(float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* ThisTickFunction) override;

protected:
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Audio")
    TObjectPtr<USoundBase> EngineLoopSound;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Audio")
    TObjectPtr<USoundBase> TyreSkidSound;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Audio|Engine", meta=(ClampMin="1000.0"))
    float IdleRPM = 3200.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Audio|Engine", meta=(ClampMin="5000.0"))
    float MaximumRPM = 15000.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Audio|Engine", meta=(ClampMin="0.1"))
    float EnginePitchRange = 1.35f;

private:
    UPROPERTY(Transient)
    TObjectPtr<UAudioComponent> EngineAudio;
    UPROPERTY(Transient)
    TObjectPtr<UAudioComponent> SkidAudio;
    TWeakObjectPtr<AFormulaCarPawn> Car;
};
