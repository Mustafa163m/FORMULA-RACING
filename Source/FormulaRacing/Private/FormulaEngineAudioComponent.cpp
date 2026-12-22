#include "FormulaEngineAudioComponent.h"
#include "FormulaCarPawn.h"
#include "Components/AudioComponent.h"
#include "Components/PrimitiveComponent.h"
#include "Kismet/GameplayStatics.h"
#include "Sound/SoundBase.h"

UFormulaEngineAudioComponent::UFormulaEngineAudioComponent()
{
    PrimaryComponentTick.bCanEverTick = true;
}

void UFormulaEngineAudioComponent::BeginPlay()
{
    Super::BeginPlay();
    Car = Cast<AFormulaCarPawn>(GetOwner());

    if (EngineLoopSound && GetOwner() && GetOwner()->GetRootComponent())
    {
        EngineAudio = UGameplayStatics::SpawnSoundAttached(
            EngineLoopSound, GetOwner()->GetRootComponent(), NAME_None,
            FVector::ZeroVector, EAttachLocation::KeepRelativeOffset,
            true, 0.65f, 0.8f, 0.0f, nullptr, nullptr, false, true);
    }

    if (TyreSkidSound && GetOwner() && GetOwner()->GetRootComponent())
    {
        SkidAudio = UGameplayStatics::SpawnSoundAttached(
            TyreSkidSound, GetOwner()->GetRootComponent(), NAME_None,
            FVector::ZeroVector, EAttachLocation::KeepRelativeOffset,
            true, 0.0f, 1.0f, 0.0f, nullptr, nullptr, false, true);
    }
}

void UFormulaEngineAudioComponent::TickComponent(
    float DeltaTime, ELevelTick TickType, FActorComponentTickFunction* ThisTickFunction)
{
    Super::TickComponent(DeltaTime, TickType, ThisTickFunction);

    AFormulaCarPawn* FormulaCar = Car.Get();
    if (!FormulaCar)
        return;

    const float Speed = FormulaCar->GetSpeedKPH();
    const float Throttle = FormulaCar->GetThrottle();
    const float RPM = FMath::Clamp(
        IdleRPM + Speed * 25.0f + Throttle * 2600.0f,
        IdleRPM, MaximumRPM);

    if (EngineAudio)
    {
        const float RPMAlpha = (RPM - IdleRPM) / FMath::Max(1.0f, MaximumRPM - IdleRPM);
        EngineAudio->SetPitchMultiplier(0.72f + RPMAlpha * EnginePitchRange);
        EngineAudio->SetVolumeMultiplier(0.48f + Throttle * 0.42f);
    }

    if (SkidAudio)
    {
        const UPrimitiveComponent* RootPrimitive = Cast<UPrimitiveComponent>(FormulaCar->GetRootComponent());
        const FVector Velocity = RootPrimitive ? RootPrimitive->GetComponentVelocity() : FVector::ZeroVector;
        const float LateralSpeed = FMath::Abs(FVector::DotProduct(
            Velocity, FormulaCar->GetActorRightVector()));
        const float SlipAmount = FMath::Clamp((LateralSpeed - 250.0f) / 1800.0f, 0.0f, 1.0f);
        SkidAudio->SetVolumeMultiplier(SlipAmount * 0.65f);
        SkidAudio->SetPitchMultiplier(0.85f + SlipAmount * 0.3f);
    }
}
