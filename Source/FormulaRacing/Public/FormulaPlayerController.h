#pragma once

#include "CoreMinimal.h"
#include "GameFramework/PlayerController.h"
#include "FormulaPlayerController.generated.h"

class UFormulaRaceHUDWidget;

/** Local player controller that creates the native touch racing HUD. */
UCLASS()
class FORMULARACING_API AFormulaPlayerController : public APlayerController
{
    GENERATED_BODY()

protected:
    virtual void BeginPlay() override;

private:
    UPROPERTY(Transient)
    TObjectPtr<UFormulaRaceHUDWidget> RaceHUD;
};
