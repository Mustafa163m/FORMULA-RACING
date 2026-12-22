#include "FormulaRacingGameMode.h"
#include "FormulaCarPawn.h"
#include "FormulaCircuitBuilder.h"
#include "FormulaPlayerController.h"
#include "FormulaRaceProgressComponent.h"
#include "Kismet/GameplayStatics.h"
#include "Engine/StaticMesh.h"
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
    TArray<AActor*> CircuitActors;
    UGameplayStatics::GetAllActorsOfClass(this, AFormulaCircuitBuilder::StaticClass(), CircuitActors);

    UStaticMesh* CarMesh = nullptr;
    int32 CircuitCheckpointCount = 3;
    if (CircuitActors.Num() > 0)
    {
        if (const AFormulaCircuitBuilder* Circuit = Cast<AFormulaCircuitBuilder>(CircuitActors[0]))
        {
            CarMesh = Circuit->GetCarBodyMesh();
            CircuitCheckpointCount = Circuit->GetCheckpointCount();
        }
    }

    TArray<AActor*> Cars;
    UGameplayStatics::GetAllActorsOfClass(this, AFormulaCarPawn::StaticClass(), Cars);
    for (AActor* Actor : Cars)
    {
        if (AFormulaCarPawn* Car = Cast<AFormulaCarPawn>(Actor))
        {
            if (CarMesh)
                Car->SetVehicleMesh(CarMesh);

            if (UFormulaRaceProgressComponent* Progress = Car->GetRaceProgress())
            {
                Progress->CheckpointsPerLap = CircuitCheckpointCount;
                Progress->StartRace();
            }
        }
    }
}
