#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Pawn.h"
#include "FormulaCarPawn.generated.h"

class UStaticMeshComponent;
class UBoxComponent;
class UStaticMesh;
class USpringArmComponent;
class UCameraComponent;
class UFormulaRaceProgressComponent;
class UFormulaEngineAudioComponent;

/** Four-contact-point formula car chassis simulation. Assign a licensed vehicle mesh in a Blueprint child. */
UCLASS()
class FORMULARACING_API AFormulaCarPawn : public APawn
{
    GENERATED_BODY()

public:
    AFormulaCarPawn();
    virtual void Tick(float DeltaSeconds) override;
    virtual void SetupPlayerInputComponent(UInputComponent* PlayerInputComponent) override;

    UFUNCTION(BlueprintCallable, Category="Driving") void SetThrottleInput(float Value);
    void SetVehicleMesh(UStaticMesh* Mesh);
    UFUNCTION(BlueprintCallable, Category="Driving") void SetSteeringInput(float Value);
    UFUNCTION(BlueprintCallable, Category="Driving") void SetBrakeInput(float Value);
    UFUNCTION(BlueprintCallable, Category="Driving") void SetHandbrakeInput(bool bPressed);
    UFUNCTION(BlueprintPure, Category="Telemetry") float GetSpeedKPH() const;
    UFUNCTION(BlueprintPure, Category="Telemetry") float GetThrottle() const { return ThrottleInput; }
    UFUNCTION(BlueprintPure, Category="Telemetry") float GetSteering() const { return SteeringInput; }
    UFUNCTION(BlueprintPure, Category="Race") UFormulaRaceProgressComponent* GetRaceProgress() const { return RaceProgress; }

protected:
    virtual void BeginPlay() override;

    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Vehicle")
    TObjectPtr<UBoxComponent> ChassisCollider;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Vehicle")
    TObjectPtr<UStaticMeshComponent> VehicleBody;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Camera")
    TObjectPtr<USpringArmComponent> CameraBoom;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Race")
    TObjectPtr<UFormulaRaceProgressComponent> RaceProgress;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Audio")
    TObjectPtr<UFormulaEngineAudioComponent> EngineAudioDynamics;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="Camera")
    TObjectPtr<UCameraComponent> FollowCamera;

    // Chassis-local suspension hardpoints: front-left, front-right, rear-left, rear-right.
    UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category="Vehicle|Suspension")
    TArray<FVector> WheelAnchors;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Suspension", meta=(ClampMin="1.0"))
    float WheelRadius = 34.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Suspension", meta=(ClampMin="1.0"))
    float SuspensionRestLength = 38.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Suspension", meta=(ClampMin="0.0"))
    float SuspensionSpringRate = 52000.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Suspension", meta=(ClampMin="0.0"))
    float SuspensionDamping = 6200.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Tyres", meta=(ClampMin="0.1"))
    float LateralGrip = 2.15f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Tyres", meta=(ClampMin="0.1"))
    float LongitudinalGrip = 1.75f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Powertrain", meta=(ClampMin="0.0"))
    float PeakDriveForce = 1250000.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Powertrain", meta=(ClampMin="0.0"))
    float PeakBrakeForce = 1500000.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Aerodynamics", meta=(ClampMin="0.0"))
    float DownforceCoefficient = 3.5f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Aerodynamics", meta=(ClampMin="0.0"))
    float DragCoefficient = 0.00042f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Steering", meta=(ClampMin="0.0", ClampMax="45.0"))
    float MaximumSteeringAngle = 23.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="Vehicle|Steering", meta=(ClampMin="1.0"))
    float HighSpeedSteeringReduction = 0.58f;

private:
    void SimulateWheel(int32 WheelIndex, float DeltaSeconds);
    void ApplyThrottle(float Value);
    void ApplySteering(float Value);
    void ApplyBrake(float Value);
    void ApplyHandbrakePressed();
    void ApplyHandbrakeReleased();

    float ThrottleInput = 0.0f;
    float SteeringInput = 0.0f;
    float BrakeInput = 0.0f;
    bool bHandbrake = false;
};
