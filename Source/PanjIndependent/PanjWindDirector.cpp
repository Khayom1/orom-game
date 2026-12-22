#include "PanjWindDirector.h"
#include "Components/CapsuleComponent.h"
#include "Engine/World.h"
#include "GameFramework/Character.h"
#include "GameFramework/PlayerController.h"
#include "Materials/MaterialParameterCollection.h"
#include "Materials/MaterialParameterCollectionInstance.h"

namespace {
bool IsVehicle(const AActor* Actor) {
    if(!IsValid(Actor)) return false;
    if(Actor->ActorHasTag(TEXT("PanjWindVehicle"))) return true;
    // Recognize the actual kinematic BMW pawn without coupling this module to its plugin.
    static const FName BmwClass(TEXT("OROMBmwM5CSPawn"));
    for(const UClass* C=Actor->GetClass();C;C=C->GetSuperClass())
        if(C->GetFName()==BmwClass) return true;
    return false;
}
bool IsWalker(const AActor* Actor) {
    return IsValid(Actor) && (Actor->IsA<ACharacter>()||Actor->ActorHasTag(TEXT("PanjWindWalker")));
}
PanjWind::P ContactCenter(const AActor* Actor,bool car) {
    if(!IsValid(Actor)) return {};
    const auto p=Actor->GetActorLocation();
    if (const ACharacter* C=Cast<ACharacter>(Actor))
        return {p.X,p.Y,p.Z-C->GetCapsuleComponent()->GetScaledCapsuleHalfHeight()};
    return {p.X,p.Y,p.Z-(car?74.:78.)};
}
void Observe(TWeakObjectPtr<AActor>& Last,PanjWind::Frame& State,AActor* Current,double Dt,bool Car) {
    if(IsValid(Current)&&Last.Get()!=Current) State={}; // no travel between identities
    const auto type=Car?PanjWind::Type::Car:PanjWind::Type::Walker;
    PanjWind::Update(State,IsValid(Current),ContactCenter(Current,Car),Dt,type);
    Last=Current;
}
FLinearColor Pos(const PanjWind::Frame& S) {
    return FLinearColor(float(S.center.x),float(S.center.y),float(S.center.z),float(S.strength));
}
FLinearColor Dir(const PanjWind::Frame& S) {
    return FLinearColor(float(S.velocity.x),float(S.velocity.y),0.f,0.f);
}
}

APanjWindDirector::APanjWindDirector() {
    PrimaryActorTick.bCanEverTick=true;
    PrimaryActorTick.TickInterval=1.f/30.f;
    PrimaryActorTick.TickGroup=TG_PostPhysics;
    bReplicates=false;
}
void APanjWindDirector::BeginPlay() {
    Super::BeginPlay();
    if(!IsValid(WindParameters)) {
        UE_LOG(LogTemp,Warning,TEXT("Panj Wind: collection missing; grass uses ambient-only defaults."));
        SetActorTickEnabled(false);
        return;
    }
    // Refuse a wrong collection instead of issuing 4 repeated bad writes per tick.
    const auto Names=WindParameters->GetVectorParameterNames();
    for (const FName Required:{FName(TEXT("WalkerPos")),FName(TEXT("WalkerDir")),FName(TEXT("CarPos")),FName(TEXT("CarDir"))})
        if (!Names.Contains(Required)) {
            UE_LOG(LogTemp,Error,TEXT("Panj Wind: missing collection parameter %s"),*Required.ToString());
            SetActorTickEnabled(false);
            return;
        }
    const auto Scalars=WindParameters->GetScalarParameterNames();
    if(!Scalars.Contains(FName(TEXT("WalkerPower")))||!Scalars.Contains(FName(TEXT("CarPower")))) {
        UE_LOG(LogTemp,Error,TEXT("Panj Wind: missing collected actor strength parameters"));
        SetActorTickEnabled(false);
        return;
    }
    Publish();
}
void APanjWindDirector::EndPlay(const EEndPlayReason::Type Reason) {
    WalkerMotion={};CarMotion={};
    Publish();
    Super::EndPlay(Reason);
}
void APanjWindDirector::Tick(float DeltaSeconds) {
    Super::Tick(DeltaSeconds);
    UWorld* World=GetWorld();
    if(!World) return;
    const auto* C=World->GetFirstPlayerController();
    AActor* Local=C?C->GetPawn():nullptr;
    AActor* Person=IsValid(WalkerSource)?WalkerSource.Get():(IsWalker(Local)?Local:nullptr);
    AActor* Car=IsValid(VehicleSource)?VehicleSource.Get():(IsVehicle(Local)?Local:nullptr);
    Observe(LastWalker,WalkerMotion,Person,DeltaSeconds,false);
    Observe(LastVehicle,CarMotion,Car,DeltaSeconds,true);
    Publish();
}
void APanjWindDirector::Publish() const {
    UWorld* World=GetWorld();
    if(!World||!WindParameters) return;
    auto* State=World->GetParameterCollectionInstance(WindParameters);
    if(!State) return;
    static const FName WalkerPos(TEXT("WalkerPos")), WalkerDir(TEXT("WalkerDir"));
    static const FName CarPos(TEXT("CarPos")), CarDir(TEXT("CarDir"));
    static const FName WalkerPower(TEXT("WalkerPower")),CarPower(TEXT("CarPower"));
    // Six scene uniform slots, never one per blade or actor tile. Separate
    // scalar power to avoid layer pin conventions around the MPC vector's alpha.
    State->SetVectorParameterValue(WalkerPos,Pos(WalkerMotion));
    State->SetVectorParameterValue(WalkerDir,Dir(WalkerMotion));
    State->SetVectorParameterValue(CarPos,Pos(CarMotion));
    State->SetVectorParameterValue(CarDir,Dir(CarMotion));
    State->SetScalarParameterValue(WalkerPower,float(WalkerMotion.strength));
    State->SetScalarParameterValue(CarPower,float(CarMotion.strength));
}
