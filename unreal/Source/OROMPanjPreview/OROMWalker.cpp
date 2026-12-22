#include "OROMWalker.h"

#include "Camera/CameraComponent.h"
#include "CollisionQueryParams.h"
#include "Engine/EngineTypes.h"
#include "Components/CapsuleComponent.h"
#include "Components/InputComponent.h"
#include "Engine/World.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/Controller.h"
#include "Math/RotationMatrix.h"

AOROMWalker::AOROMWalker()
{
    GetCapsuleComponent()->InitCapsuleSize(34.0f, 88.0f);
    GetCharacterMovement()->MaxWalkSpeed = 390.0f;
    GetCharacterMovement()->MaxStepHeight = 42.0f;
    GetCharacterMovement()->JumpZVelocity = 390.0f;
    GetCharacterMovement()->AirControl = 0.22f;
    GetCharacterMovement()->bOrientRotationToMovement = false;
    bUseControllerRotationYaw = true;
    bUseControllerRotationPitch = false;
    bUseControllerRotationRoll = false;

    WalkCamera = CreateDefaultSubobject<UCameraComponent>(TEXT("WalkCamera"));
    WalkCamera->SetupAttachment(GetCapsuleComponent());
    WalkCamera->SetRelativeLocation(FVector(0.0, 0.0, 74.0));
    WalkCamera->SetFieldOfView(75.0f);
    WalkCamera->bUsePawnControlRotation = true;
}

void AOROMWalker::BeginPlay()
{
    Super::BeginPlay();

    const FVector Start = GetActorLocation();
    const FVector End = Start - FVector(0.0, 0.0, 350.0);
    FHitResult Hit;
    const FCollisionQueryParams Query(SCENE_QUERY_STAT(OROMSpawnGround), false, this);
    const bool bGround = GetWorld()->LineTraceSingleByChannel(Hit, Start, End, ECC_Pawn, Query);
    UE_LOG(LogTemp, Display, TEXT("OROM_UE58_WALKER_READY map=%s spawn_ground=%d"), *GetWorld()->GetMapName(), bGround ? 1 : 0);
}

void AOROMWalker::SetupPlayerInputComponent(UInputComponent* Input)
{
    Super::SetupPlayerInputComponent(Input);
    Input->BindAxis(TEXT("OROM_MoveForward"), this, &AOROMWalker::MoveForward);
    Input->BindAxis(TEXT("OROM_MoveRight"), this, &AOROMWalker::MoveRight);
    Input->BindAxis(TEXT("OROM_MouseTurn"), this, &APawn::AddControllerYawInput);
    Input->BindAxis(TEXT("OROM_MouseLook"), this, &APawn::AddControllerPitchInput);
    Input->BindAxis(TEXT("OROM_StickTurn"), this, &AOROMWalker::TurnStick);
    Input->BindAxis(TEXT("OROM_StickLook"), this, &AOROMWalker::LookStick);
    Input->BindAction(TEXT("OROM_Jump"), IE_Pressed, this, &AOROMWalker::StartJump);
    Input->BindAction(TEXT("OROM_Jump"), IE_Released, this, &AOROMWalker::EndJump);
}

void AOROMWalker::MoveForward(float Value)
{
    if (Controller && !FMath::IsNearlyZero(Value))
    {
        const FRotator Yaw(0.0, Controller->GetControlRotation().Yaw, 0.0);
        AddMovementInput(FRotationMatrix(Yaw).GetUnitAxis(EAxis::X), Value);
    }
}

void AOROMWalker::MoveRight(float Value)
{
    if (Controller && !FMath::IsNearlyZero(Value))
    {
        const FRotator Yaw(0.0, Controller->GetControlRotation().Yaw, 0.0);
        AddMovementInput(FRotationMatrix(Yaw).GetUnitAxis(EAxis::Y), Value);
    }
}

void AOROMWalker::TurnStick(float Value)
{
    AddControllerYawInput(Value * 100.0f * GetWorld()->GetDeltaSeconds());
}

void AOROMWalker::LookStick(float Value)
{
    AddControllerPitchInput(Value * 80.0f * GetWorld()->GetDeltaSeconds());
}

void AOROMWalker::StartJump() { Jump(); }
void AOROMWalker::EndJump() { StopJumping(); }
