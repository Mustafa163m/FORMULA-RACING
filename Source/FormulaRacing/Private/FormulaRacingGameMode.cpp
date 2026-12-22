#include "FormulaRacingGameMode.h"
#include "FormulaCarPawn.h"
AFormulaRacingGameMode::AFormulaRacingGameMode()
{
    DefaultPawnClass = AFormulaCarPawn::StaticClass();
}