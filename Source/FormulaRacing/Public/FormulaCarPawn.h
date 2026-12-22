#pragma once
#include "CoreMinimal.h"
#include "GameFramework/Pawn.h"
#include "FormulaCarPawn.generated.h"

class UStaticMeshComponent;
class USpringArmComponent;
class UCameraComponent;

/** Physics-driven gameplay prototype. Assign a licensed vehicle mesh and collision in a Blueprint child. */
UCLASS()
class FORMULARACING_API AFormulaCarPawn : public APawn
{
    GENERATED_BODY()
public:
    AFormulaCarPawn();
    virtual void Tick(float DeltaSeconds) override;
    virtual void SetupPlayerInputComponent(UInputComponent* PlayerInputComponent) override;

    UFUNCTION(BlueprintCallable, Category="Driving") void SetThrottleInput(float Value);
    UFUNCTION(BlueprintCallable, Category="Driving") void SetSteeringInput(float Value);
    UFUNCTION(BlueprintCallable, Category="Driving") void SetHandbrakeInput(bool bPressed);

protected:
    virtual void BeginPlay() override;
    void ApplyThrottle(float Value);
    void ApplySteering(float Value);
    void ApplyHandbrakePressed();
    void ApplyHandbrakeReleased();

    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Vehicle")
    TObjectPtr<UStaticMeshComponent> VehicleBody;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Camera")
    TObjectPtr<USpringArmComponent> CameraBoom;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Camera")
    TObjectPtr<UCameraComponent> FollowCamera;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Driving|Tuning", meta=(ClampMin="0.0"))
    float EngineForce = 145000.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Driving|Tuning", meta=(ClampMin="0.0"))
    float SteeringTorque = 9500000.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Driving|Tuning", meta=(ClampMin="0.0"))
    float MaxSteeringSpeed = 9000.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Driving|Tuning", meta=(ClampMin="0.0"))
    float BrakeForce = 90000.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Driving|Tuning")
    float DownforceScale = 2.2f;

private:
    float ThrottleInput = 0.0f;
    float SteeringInput = 0.0f;
    bool bHandbrake = false;
};