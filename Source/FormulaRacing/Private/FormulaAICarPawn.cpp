#include "FormulaAICarPawn.h"
#include "FormulaRacingAIController.h"

AFormulaAICarPawn::AFormulaAICarPawn()
{
    AIControllerClass = AFormulaRacingAIController::StaticClass();
    AutoPossessAI = EAutoPossessAI::PlacedInWorldOrSpawned;
}
