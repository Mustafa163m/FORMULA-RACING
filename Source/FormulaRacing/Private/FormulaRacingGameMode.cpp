#include "FormulaRacingGameMode.h"
#include "FormulaCarPawn.h"
#include "FormulaPlayerController.h"
#include "FormulaRaceProgressComponent.h"
#include "Kismet/GameplayStatics.h"
#include "TimerManager.h"

AFormulaRacingGameMode::AFormulaRacingGameMode()
{
    DefaultPawnClass = AFormulaCarPawn::StaticClass();
    PlayerControllerClass = AFormulaPlayerController::StaticClass();
}

void AFormulaRacingGameMode::BeginPlay()
{
    Super::BeginPlay();
    if (StartCountdownSeconds <= 0.0f)
    {
        StartAllCarTimers();
        return;
    }

    FTimerHandle CountdownHandle;
    GetWorldTimerManager().SetTimer(
        CountdownHandle, this, &AFormulaRacingGameMode::StartAllCarTimers,
        StartCountdownSeconds, false);
}

void AFormulaRacingGameMode::StartAllCarTimers()
{
    TArray<AActor*> Cars;
    UGameplayStatics::GetAllActorsOfClass(this, AFormulaCarPawn::StaticClass(), Cars);
    for (AActor* Actor : Cars)
    {
        if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(Actor))
        {
            if (UFormulaRaceProgressComponent* Progress = Car->GetRaceProgress())
                Progress->StartRace();
        }
    }
}
