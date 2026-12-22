#include "FormulaCheckpoint.h"
#include "Components/BoxComponent.h"
#include "FormulaRaceProgressComponent.h"

AFormulaCheckpoint::AFormulaCheckpoint()
{
    PrimaryActorTick.bCanEverTick = false;
    Trigger = CreateDefaultSubobject<UBoxComponent>(TEXT("CheckpointTrigger"));
    SetRootComponent(Trigger);
    Trigger->SetBoxExtent(FVector(650.0f, 1200.0f, 300.0f));
    Trigger->SetCollisionEnabled(ECollisionEnabled::QueryOnly);
    Trigger->SetCollisionObjectType(ECC_WorldDynamic);
    Trigger->SetCollisionResponseToAllChannels(ECR_Ignore);
    Trigger->SetCollisionResponseToChannel(ECC_Pawn, ECR_Overlap);
    Trigger->SetGenerateOverlapEvents(true);
    Trigger->OnComponentBeginOverlap.AddDynamic(this, &AFormulaCheckpoint::HandleOverlap);
}

void AFormulaCheckpoint::HandleOverlap(
    UPrimitiveComponent* OverlappedComponent, AActor* OtherActor,
    UPrimitiveComponent* OtherComponent, int32 OtherBodyIndex, bool bFromSweep,
    const FHitResult& SweepResult)
{
    if (!OtherActor)
        return;

    if (UFormulaRaceProgressComponent* Progress =
        OtherActor->FindComponentByClass<UFormulaRaceProgressComponent>())
    {
        Progress->RegisterCheckpoint(CheckpointIndex);
    }
}
