#include "FormulaRaceHUDWidget.h"
#include "FormulaCarPawn.h"
#include "FormulaRaceProgressComponent.h"
#include "Components/CanvasPanel.h"
#include "Components/CanvasPanelSlot.h"
#include "Components/Button.h"
#include "Components/TextBlock.h"

void UFormulaRaceHUDWidget::NativeConstruct()
{
    Super::NativeConstruct();

    if (!WidgetTree)
        return;

    RootCanvas = WidgetTree->ConstructWidget<UCanvasPanel>(UCanvasPanel::StaticClass(), TEXT("RaceHUDCanvas"));
    WidgetTree->RootWidget = RootCanvas;

    SpeedText = WidgetTree->ConstructWidget<UTextBlock>(UTextBlock::StaticClass(), TEXT("SpeedReadout"));
    SpeedText->SetText(FText::FromString(TEXT("000 KM/H")));
    SpeedText->SetColorAndOpacity(FSlateColor(FLinearColor::White));
    SpeedText->SetJustification(ETextJustify::Left);
    FSlateFontInfo SpeedFont = SpeedText->GetFont();
    SpeedFont.Size = 34;
    SpeedText->SetFont(SpeedFont);
    if (UCanvasPanelSlot* Slot = RootCanvas->AddChildToCanvas(SpeedText))
    {
        Slot->SetAnchors(FAnchors(0.0f, 0.0f, 0.0f, 0.0f));
        Slot->SetOffsets(FMargin(32.0f, 26.0f, 280.0f, 54.0f));
    }

    LapText = WidgetTree->ConstructWidget<UTextBlock>(UTextBlock::StaticClass(), TEXT("LapReadout"));
    LapText->SetText(FText::FromString(TEXT("LAP 1 / 5   •   00:00.000")));
    LapText->SetColorAndOpacity(FSlateColor(FLinearColor(0.88f, 0.92f, 1.0f, 1.0f)));
    FSlateFontInfo LapFont = LapText->GetFont();
    LapFont.Size = 19;
    LapText->SetFont(LapFont);
    if (UCanvasPanelSlot* Slot = RootCanvas->AddChildToCanvas(LapText))
    {
        Slot->SetAnchors(FAnchors(0.0f, 0.0f, 0.0f, 0.0f));
        Slot->SetOffsets(FMargin(34.0f, 78.0f, 360.0f, 38.0f));
    }

    CreateControlButton(FText::FromString(TEXT("LEFT")), FAnchors(0.0f, 1.0f), FMargin(28.0f, -34.0f, 112.0f, 92.0f))
        ->OnPressed.AddDynamic(this, &UFormulaRaceHUDWidget::LeftPressed);
    CreateControlButton(FText::FromString(TEXT("RIGHT")), FAnchors(0.0f, 1.0f), FMargin(154.0f, -34.0f, 112.0f, 92.0f))
        ->OnPressed.AddDynamic(this, &UFormulaRaceHUDWidget::RightPressed);
    CreateControlButton(FText::FromString(TEXT("BRAKE")), FAnchors(1.0f, 1.0f), FMargin(-274.0f, -34.0f, 112.0f, 92.0f))
        ->OnPressed.AddDynamic(this, &UFormulaRaceHUDWidget::BrakePressed);
    CreateControlButton(FText::FromString(TEXT("THROTTLE")), FAnchors(1.0f, 1.0f), FMargin(-148.0f, -34.0f, 120.0f, 92.0f))
        ->OnPressed.AddDynamic(this, &UFormulaRaceHUDWidget::ThrottlePressed);

    // Release delegates are bound separately so controls never remain stuck after touch-up.
    TArray<UButton*> Buttons;
    RootCanvas->GetAllChildren(Buttons);
    if (Buttons.IsValidIndex(0)) Buttons[0]->OnReleased.AddDynamic(this, &UFormulaRaceHUDWidget::LeftReleased);
    if (Buttons.IsValidIndex(1)) Buttons[1]->OnReleased.AddDynamic(this, &UFormulaRaceHUDWidget::RightReleased);
    if (Buttons.IsValidIndex(2)) Buttons[2]->OnReleased.AddDynamic(this, &UFormulaRaceHUDWidget::BrakeReleased);
    if (Buttons.IsValidIndex(3)) Buttons[3]->OnReleased.AddDynamic(this, &UFormulaRaceHUDWidget::ThrottleReleased);
}

UButton* UFormulaRaceHUDWidget::CreateControlButton(
    const FText& Caption, const FAnchors& Anchors, const FMargin& Offsets)
{
    UButton* Button = WidgetTree->ConstructWidget<UButton>(UButton::StaticClass());
    Button->SetBackgroundColor(FLinearColor(0.025f, 0.045f, 0.075f, 0.78f));

    UTextBlock* Label = WidgetTree->ConstructWidget<UTextBlock>(UTextBlock::StaticClass());
    Label->SetText(Caption);
    Label->SetJustification(ETextJustify::Center);
    Label->SetColorAndOpacity(FSlateColor(FLinearColor::White));
    FSlateFontInfo Font = Label->GetFont();
    Font.Size = 18;
    Font.Typeface = FName(TEXT("Bold"));
    Label->SetFont(Font);
    Button->AddChild(Label);

    if (UCanvasPanelSlot* Slot = RootCanvas->AddChildToCanvas(Button))
    {
        Slot->SetAnchors(Anchors);
        Slot->SetAlignment(FVector2D(0.0f, 1.0f));
        Slot->SetOffsets(Offsets);
    }
    return Button;
}

void UFormulaRaceHUDWidget::NativeTick(const FGeometry& MyGeometry, float InDeltaTime)
{
    Super::NativeTick(MyGeometry, InDeltaTime);
    const AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn());
    if (!Car)
        return;

    if (SpeedText)
        SpeedText->SetText(FText::FromString(FString::Printf(TEXT("%03.0f KM/H"), Car->GetSpeedKPH())));

    if (LapText)
    {
        const UFormulaRaceProgressComponent* Progress = Car->GetRaceProgress();
        if (Progress)
        {
            const int32 Lap = Progress->GetCurrentLap();
            const int32 TotalLaps = Progress->TotalLaps;
            const float Time = Progress->GetCurrentLapTime();
            const int32 Minutes = FMath::FloorToInt(Time / 60.0f);
            const float Seconds = FMath::Fmod(Time, 60.0f);
            LapText->SetText(FText::FromString(FString::Printf(
                TEXT("LAP %d / %d   •   %02d:%06.3f"), Lap, TotalLaps, Minutes, Seconds)));
        }
    }
}

void UFormulaRaceHUDWidget::SetSteering(float Value)
{
    if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn()))
        Car->SetSteeringInput(Value);
}
void UFormulaRaceHUDWidget::LeftPressed() { SetSteering(-1.0f); }
void UFormulaRaceHUDWidget::LeftReleased() { if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn())) Car->SetSteeringInput(0.0f); }
void UFormulaRaceHUDWidget::RightPressed() { SetSteering(1.0f); }
void UFormulaRaceHUDWidget::RightReleased() { if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn())) Car->SetSteeringInput(0.0f); }
void UFormulaRaceHUDWidget::ThrottlePressed() { if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn())) Car->SetThrottleInput(1.0f); }
void UFormulaRaceHUDWidget::ThrottleReleased() { if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn())) Car->SetThrottleInput(0.0f); }
void UFormulaRaceHUDWidget::BrakePressed() { if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn())) Car->SetBrakeInput(1.0f); }
void UFormulaRaceHUDWidget::BrakeReleased() { if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn())) Car->SetBrakeInput(0.0f); }
