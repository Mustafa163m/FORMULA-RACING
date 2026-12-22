#pragma once

#include "CoreMinimal.h"
#include "Blueprint/UserWidget.h"
#include "FormulaRaceHUDWidget.generated.h"

class UCanvasPanel;
class UButton;
class UTextBlock;

/** Native touch-first racing HUD: steering, throttle, brake, speed and lap telemetry. */
UCLASS()
class FORMULARACING_API UFormulaRaceHUDWidget : public UUserWidget
{
    GENERATED_BODY()

protected:
    virtual void NativeConstruct() override;
    virtual void NativeTick(const FGeometry& MyGeometry, float InDeltaTime) override;

    UFUNCTION() void LeftPressed();
    UFUNCTION() void LeftReleased();
    UFUNCTION() void RightPressed();
    UFUNCTION() void RightReleased();
    UFUNCTION() void ThrottlePressed();
    UFUNCTION() void ThrottleReleased();
    UFUNCTION() void BrakePressed();
    UFUNCTION() void BrakeReleased();

private:
    UButton* CreateControlButton(const FText& Caption, const FAnchors& Anchors, const FMargin& Offsets);
    void SetSteering(float Value);

    TObjectPtr<UCanvasPanel> RootCanvas;
    TObjectPtr<UTextBlock> SpeedText;
    TObjectPtr<UTextBlock> LapText;
};
