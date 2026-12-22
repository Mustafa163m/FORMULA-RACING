#pragma once

#include "CoreMinimal.h"
#include "FormulaCarPawn.h"
#include "FormulaAICarPawn.generated.h"

/** Drop-in opponent pawn that automatically receives the spline racing AI controller. */
UCLASS()
class FORMULARACING_API AFormulaAICarPawn : public AFormulaCarPawn
{
    GENERATED_BODY()

public:
    AFormulaAICarPawn();
};
