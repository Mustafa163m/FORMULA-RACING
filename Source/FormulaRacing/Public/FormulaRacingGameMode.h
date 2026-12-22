#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "FormulaRacingGameMode.generated.h"

/** Default race mode: player pawn/controller setup and synchronized race start. */
UCLASS()
class FORMULARACING_API AFormulaRacingGameMode : public AGameModeBase
{
    GENERATED_BODY()

public:
    AFormulaRacingGameMode();

protected:
    virtual void BeginPlay() override;

    UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category="Race", meta=(ClampMin="0.0", ClampMax="30.0"))
    float StartCountdownSeconds = 4.0f;

private:
    void StartAllCarTimers();
};
