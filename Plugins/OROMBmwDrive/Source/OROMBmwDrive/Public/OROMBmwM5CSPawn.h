#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Pawn.h"
#include "GameFramework/GameModeBase.h"
#include "BmwDriveModel.h"
#include "OROMBmwM5CSPawn.generated.h"

class UBoxComponent;
class UCameraComponent;
class USpringArmComponent;
class UStaticMesh;
class UStaticMeshComponent;
class USceneComponent;

UCLASS(Blueprintable)
class OROMBMWDRIVE_API AOROMBmwM5CSPawn : public APawn
{
    GENERATED_BODY()
public:
    AOROMBmwM5CSPawn();
    virtual void Tick(float DeltaSeconds) override;

    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="BMW|Rig") TObjectPtr<UBoxComponent> ChassisCollision;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="BMW|Rig") TObjectPtr<UStaticMeshComponent> BodyMesh;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="BMW|Rig") TObjectPtr<UStaticMeshComponent> WheelFL;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="BMW|Rig") TObjectPtr<UStaticMeshComponent> WheelFR;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="BMW|Rig") TObjectPtr<UStaticMeshComponent> WheelRL;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="BMW|Rig") TObjectPtr<UStaticMeshComponent> WheelRR;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="BMW|Rig") TObjectPtr<USpringArmComponent> ChaseArm;
    UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category="BMW|Rig") TObjectPtr<UCameraComponent> ViewCamera;

    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="BMW|Inputs")
    bool bPollKeyboardAndGamepad = true;

    // Preview grip factor: dry reference 1, wet e.g. .66, dirt e.g. .55. Set on surface transitions.
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="BMW|Surface", meta=(ClampMin="0.15", ClampMax="1.5"))
    float RoadGripScale = 1.0f;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="BMW|Surface")
    TEnumAsByte<ECollisionChannel> GroundChannel = ECC_Visibility;
    UPROPERTY(EditAnywhere, BlueprintReadWrite, Category="BMW|Surface")
    bool bTraceComplexGround = true;

    UFUNCTION(BlueprintCallable, Category="BMW|Inputs")
    void SetDriveInputs(float Throttle, float Brake, float Steering, bool bParkingBrake);
    UFUNCTION(BlueprintCallable, Category="BMW|Inputs")
    void SelectReverse(bool bReverse);
    UFUNCTION(BlueprintCallable, Category="BMW|Rig")
    void ConfigureMeshes(UStaticMesh* Chassis, UStaticMesh* FrontWheel, UStaticMesh* RearWheel);
    UFUNCTION(BlueprintCallable, Category="BMW|Rig")
    void ResetVehiclePose(FVector CenterAboveGroundCm, float HeadingDegrees);

    UFUNCTION(BlueprintPure, Category="BMW|Telemetry")
    float GetSpeedKmh() const;
    UFUNCTION(BlueprintPure, Category="BMW|Telemetry")
    float GetEngineRPM() const;
    UFUNCTION(BlueprintPure, Category="BMW|Telemetry")
    int32 GetDriveGear() const;
    UFUNCTION(BlueprintPure, Category="BMW|Telemetry")
    bool IsRoadSupported() const;
    UFUNCTION(BlueprintPure, Category="BMW|Telemetry")
    float GetVerticalSpeedMps() const;
    UFUNCTION(BlueprintPure, Category="BMW|Telemetry")
    float GetSkidIntensity() const;
    UFUNCTION(BlueprintPure, Category="BMW|Telemetry")
    float GetLastLandingClosingSpeedMps() const;

private:
    static constexpr float CenterHeightCm = 74.f;
    UPROPERTY() TObjectPtr<USceneComponent> BodyPose;
    UPROPERTY() TObjectPtr<USceneComponent> PivotFL;
    UPROPERTY() TObjectPtr<USceneComponent> PivotFR;
    UPROPERTY() TObjectPtr<USceneComponent> PivotRL;
    UPROPERTY() TObjectPtr<USceneComponent> PivotRR;

    OromBmw::Model Drive;
    OromBmw::Inputs Controls;
    double SecondsPending=0., VerticalMps=0.;
    double WheelDegrees[4]{}, WheelDegreesPerSecond[4]{};
    double LastLandingMps=0.;
    FVector AirVelocityMps=FVector::ZeroVector;
    double FrontSteerDegrees[2]{};
    bool bPreviousReverseKey=false, bGrounded=false, bFloorInitialized=false;
    FVector FloorUp=FVector::UpVector;

    struct FSupport { bool bFound=false; FVector Normal=FVector::UpVector; double CenterFloorZ=0.; };
    FSupport ReadFloor(const FVector& Location, float Heading) const;
    void AdvanceChassis(float DeltaSeconds);
    void UpdateWheelTransforms(float DeltaSeconds);
};

UCLASS()
class OROMBMWDRIVE_API AOROMBmwDriveGameMode : public AGameModeBase
{
    GENERATED_BODY()
public:
    AOROMBmwDriveGameMode();
};
