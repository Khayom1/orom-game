#pragma once
#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "PanjWindMath.h"
#include "PanjWindDirector.generated.h"

class UMaterialParameterCollection;

UCLASS(Blueprintable)
class PANJINDEPENDENT_API APanjWindDirector : public AActor
{
    GENERATED_BODY()
public:
    APanjWindDirector();
    virtual void BeginPlay() override;
    virtual void EndPlay(const EEndPlayReason::Type Reason) override;
    virtual void Tick(float DeltaSeconds) override;

    UPROPERTY(EditInstanceOnly, BlueprintReadWrite, Category="Panj|Wind")
    TObjectPtr<UMaterialParameterCollection> WindParameters;
    UPROPERTY(EditInstanceOnly, BlueprintReadWrite, Category="Panj|Wind")
    TObjectPtr<AActor> WalkerSource;
    UPROPERTY(EditInstanceOnly, BlueprintReadWrite, Category="Panj|Wind")
    TObjectPtr<AActor> VehicleSource;

private:
    TWeakObjectPtr<AActor> LastWalker,LastVehicle;
    PanjWind::Frame WalkerMotion,CarMotion;
    void Publish() const;
};
