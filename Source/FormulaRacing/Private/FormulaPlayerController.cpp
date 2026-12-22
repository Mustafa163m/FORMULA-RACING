#include "FormulaPlayerController.h"
#include "FormulaRaceHUDWidget.h"
#include "Blueprint/UserWidget.h"

void AFormulaPlayerController::BeginPlay()
{
    Super::BeginPlay();

    bShowMouseCursor = false;
    bEnableTouchEvents = true;
    bEnableClickEvents = true;

    if (IsLocalController())
    {
        RaceHUD = CreateWidget<UFormulaRaceHUDWidget>(this, UFormulaRaceHUDWidget::StaticClass());
        if (RaceHUD)
            RaceHUD->AddToViewport(10);
    }
}
