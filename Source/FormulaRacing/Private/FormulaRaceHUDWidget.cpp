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
    FSlateFontInfo SpeedFont = SpeedText->GetFont();
    SpeedFont.Size = 34;
    SpeedText->SetFont(SpeedFont);
    if (UCanvasPanelSlot* Slot = RootCanvas->AddChildToCanvas(SpeedText))
    {
        Slot->SetAnchors(FAnchors(0.0f, 0.0f, 0.0f, 0.0f));
        Slot->SetOffsets(FMargin(32.0f, 26.0f, 280.0f, 54.0f));
    }

    PositionText = WidgetTree->ConstructWidget<UTextBlock>(UTextBlock::StaticClass(), TEXT("PositionReadout"));
    PositionText->SetText(FText::FromString(TEXT("P 01")));
    PositionText->SetColorAndOpacity(FSlateColor(FLinearColor(1.0f, 0.78f, 0.18f, 1.0f)));
    FSlateFontInfo PositionFont = PositionText->GetFont();
    PositionFont.Size = 30;
    PositionText->SetFont(PositionFont);
    if (UCanvasPanelSlot* Slot = RootCanvas->AddChildToCanvas(PositionText))
    {
        Slot->SetAnchors(FAnchors(1.0f, 0.0f, 1.0f, 0.0f));
        Slot->SetAlignment(FVector2D(1.0f, 0.0f));
        Slot->SetOffsets(FMargin(-30.0f, 28.0f, 130.0f, 50.0f));
    }

    LapText = WidgetTree->ConstructWidget<UTextBlock>(UTextBlock::StaticClass(), TEXT("LapReadout"));
    LapText->SetText(FText::FromString(TEXT("LAP 1 / 5   |   00:00.000")));
    LapText->SetColorAndOpacity(FSlateColor(FLinearColor(0.88f, 0.92f, 1.0f, 1.0f)));
    FSlateFontInfo LapFont = LapText->GetFont();
    LapFont.Size = 19;
    LapText->SetFont(LapFont);
    if (UCanvasPanelSlot* Slot = RootCanvas->AddChildToCanvas(LapText))
    {
        Slot->SetAnchors(FAnchors(0.0f, 0.0f, 0.0f, 0.0f));
        Slot->SetOffsets(FMargin(34.0f, 78.0f, 360.0f, 38.0f));
    }

    UButton* LeftButton = CreateControlButton(FText::FromString(TEXT("LEFT")), FAnchors(0.0f, 1.0f, 0.0f, 1.0f), FMargin(28.0f, -126.0f, 112.0f, 92.0f));
    LeftButton->OnPressed.AddDynamic(this, &UFormulaRaceHUDWidget::LeftPressed);
    LeftButton->OnReleased.AddDynamic(this, &UFormulaRaceHUDWidget::LeftReleased);

    UButton* RightButton = CreateControlButton(FText::FromString(TEXT("RIGHT")), FAnchors(0.0f, 1.0f, 0.0f, 1.0f), FMargin(154.0f, -126.0f, 112.0f, 92.0f));
    RightButton->OnPressed.AddDynamic(this, &UFormulaRaceHUDWidget::RightPressed);
    RightButton->OnReleased.AddDynamic(this, &UFormulaRaceHUDWidget::RightReleased);

    UButton* BrakeButton = CreateControlButton(FText::FromString(TEXT("BRAKE")), FAnchors(1.0f, 1.0f, 1.0f, 1.0f), FMargin(-274.0f, -126.0f, 112.0f, 92.0f));
    BrakeButton->OnPressed.AddDynamic(this, &UFormulaRaceHUDWidget::BrakePressed);
    BrakeButton->OnReleased.AddDynamic(this, &UFormulaRaceHUDWidget::BrakeReleased);

    UButton* ThrottleButton = CreateControlButton(FText::FromString(TEXT("THROTTLE")), FAnchors(1.0f, 1.0f, 1.0f, 1.0f), FMargin(-148.0f, -126.0f, 120.0f, 92.0f));
    ThrottleButton->OnPressed.AddDynamic(this, &UFormulaRaceHUDWidget::ThrottlePressed);
    ThrottleButton->OnReleased.AddDynamic(this, &UFormulaRaceHUDWidget::ThrottleReleased);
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

    const UFormulaRaceProgressComponent* Progress = Car->GetRaceProgress();
    if (PositionText && Progress)
        PositionText->SetText(FText::FromString(FString::Printf(TEXT("P %02d"), Progress->GetRacePosition())));

    if (LapText)
    {
        if (Progress)
        {
            const float Time = Progress->GetCurrentLapTime();
            const int32 Minutes = FMath::FloorToInt(Time / 60.0f);
            const float Seconds = FMath::Fmod(Time, 60.0f);
            LapText->SetText(FText::FromString(FString::Printf(
                TEXT("LAP %d / %d   |   %02d:%06.3f"),
                Progress->GetCurrentLap(), Progress->TotalLaps, Minutes, Seconds)));
        }
    }
}

void UFormulaRaceHUDWidget::UpdateSteering()
{
    if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn()))
        Car->SetSteeringInput((bRightHeld ? 1.0f : 0.0f) - (bLeftHeld ? 1.0f : 0.0f));
}
void UFormulaRaceHUDWidget::LeftPressed() { bLeftHeld = true; UpdateSteering(); }
void UFormulaRaceHUDWidget::LeftReleased() { bLeftHeld = false; UpdateSteering(); }
void UFormulaRaceHUDWidget::RightPressed() { bRightHeld = true; UpdateSteering(); }
void UFormulaRaceHUDWidget::RightReleased() { bRightHeld = false; UpdateSteering(); }
void UFormulaRaceHUDWidget::ThrottlePressed() { if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn())) Car->SetThrottleInput(1.0f); }
void UFormulaRaceHUDWidget::ThrottleReleased() { if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn())) Car->SetThrottleInput(0.0f); }
void UFormulaRaceHUDWidget::BrakePressed() { if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn())) Car->SetBrakeInput(1.0f); }
void UFormulaRaceHUDWidget::BrakeReleased() { if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(GetOwningPlayerPawn())) Car->SetBrakeInput(0.0f); }
