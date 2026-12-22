#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Character.h"
#include "OROMWalker.generated.h"

class UCameraComponent;

UCLASS()
class AOROMWalker final : public ACharacter
{
    GENERATED_BODY()

public:
    AOROMWalker();
    virtual void BeginPlay() override;
    virtual void SetupPlayerInputComponent(UInputComponent* PlayerInputComponent) override;

private:
    UPROPERTY(VisibleAnywhere, Category = "OROM")
    TObjectPtr<UCameraComponent> WalkCamera;

    void MoveForward(float Value);
    void MoveRight(float Value);
    void TurnStick(float Value);
    void LookStick(float Value);
    void StartJump();
    void EndJump();
};
