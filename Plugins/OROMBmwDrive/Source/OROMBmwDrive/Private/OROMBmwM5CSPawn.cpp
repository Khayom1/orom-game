#include "OROMBmwM5CSPawn.h"
#include "BmwTerrainFlight.h"

#include "Camera/CameraComponent.h"
#include "CollisionShape.h"
#include "Components/BoxComponent.h"
#include "Components/SceneComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/SpringArmComponent.h"
#include "InputCoreTypes.h"
#include "Math/RotationMatrix.h"

namespace {
constexpr double CmPerM=100.;
constexpr double FrontX=(1.-.53)*OromBmw::Specs::wheelbase*CmPerM;
constexpr double RearX=-.53*OromBmw::Specs::wheelbase*CmPerM;
constexpr double FrontY=OromBmw::Specs::trackF*CmPerM/2.;
constexpr double RearY=OromBmw::Specs::trackR*CmPerM/2.;
const FVector2D WheelOffsets[]={{FrontX,-FrontY},{FrontX,FrontY},{RearX,-RearY},{RearX,RearY}};
FVector HeadingVector(double Heading) {return FRotator(0.,Heading,0.).Vector();}
FVector OrientationForward(double Heading,const FVector& Up) {
    return FVector::VectorPlaneProject(HeadingVector(Heading),Up).GetSafeNormal();
}
}

AOROMBmwM5CSPawn::AOROMBmwM5CSPawn()
{
    PrimaryActorTick.bCanEverTick=true;
    PrimaryActorTick.TickGroup=TG_PrePhysics;
    ChassisCollision=CreateDefaultSubobject<UBoxComponent>(TEXT("ChassisCollision"));
    SetRootComponent(ChassisCollision);
    ChassisCollision->InitBoxExtent(FVector(246.,92.,56.));
    ChassisCollision->SetCollisionProfileName(TEXT("Pawn"));
    ChassisCollision->SetCanEverAffectNavigation(false);
    ChassisCollision->SetGenerateOverlapEvents(false);

    BodyPose=CreateDefaultSubobject<USceneComponent>(TEXT("BodyPose"));
    BodyPose->SetupAttachment(RootComponent);
    BodyMesh=CreateDefaultSubobject<UStaticMeshComponent>(TEXT("BodyMesh"));
    BodyMesh->SetupAttachment(BodyPose);
    BodyMesh->SetRelativeLocation(FVector(0.,0.,-CenterHeightCm));
    BodyMesh->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    BodyMesh->SetCanEverAffectNavigation(false);

    PivotFL=CreateDefaultSubobject<USceneComponent>(TEXT("PivotFL"));
    PivotFR=CreateDefaultSubobject<USceneComponent>(TEXT("PivotFR"));
    PivotRL=CreateDefaultSubobject<USceneComponent>(TEXT("PivotRL"));
    PivotRR=CreateDefaultSubobject<USceneComponent>(TEXT("PivotRR"));
    WheelFL=CreateDefaultSubobject<UStaticMeshComponent>(TEXT("WheelFL"));
    WheelFR=CreateDefaultSubobject<UStaticMeshComponent>(TEXT("WheelFR"));
    WheelRL=CreateDefaultSubobject<UStaticMeshComponent>(TEXT("WheelRL"));
    WheelRR=CreateDefaultSubobject<UStaticMeshComponent>(TEXT("WheelRR"));
    USceneComponent* Pivots[]={PivotFL,PivotFR,PivotRL,PivotRR};
    UStaticMeshComponent* Meshes[]={WheelFL,WheelFR,WheelRL,WheelRR};
    for (int32 i=0;i<4;++i) {
        Pivots[i]->SetupAttachment(RootComponent);
        const double WheelHeight=(i<2?Drive.cfg.radiusF:Drive.cfg.radiusR)*CmPerM;
        Pivots[i]->SetRelativeLocation(FVector(WheelOffsets[i].X,WheelOffsets[i].Y,WheelHeight-CenterHeightCm));
        Meshes[i]->SetupAttachment(Pivots[i]);
        Meshes[i]->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Meshes[i]->SetCanEverAffectNavigation(false);
    }
    ChaseArm=CreateDefaultSubobject<USpringArmComponent>(TEXT("ChaseArm"));
    ChaseArm->SetupAttachment(RootComponent);
    ChaseArm->SetRelativeLocation(FVector(0.,0.,125.));
    ChaseArm->SetRelativeRotation(FRotator(-9.,0.,0.));
    ChaseArm->TargetArmLength=630.f;
    ChaseArm->bEnableCameraLag=true;
    ChaseArm->CameraLagSpeed=9.f;
    ChaseArm->bEnableCameraRotationLag=true;
    ChaseArm->CameraRotationLagSpeed=13.f;
    ChaseArm->bInheritPitch=false;
    ChaseArm->bInheritRoll=false;
    ChaseArm->ProbeSize=12.f;
    ViewCamera=CreateDefaultSubobject<UCameraComponent>(TEXT("ViewCamera"));
    ViewCamera->SetupAttachment(ChaseArm,USpringArmComponent::SocketName);
    ViewCamera->SetFieldOfView(70.f);
}

void AOROMBmwM5CSPawn::SetDriveInputs(float Throttle,float Brake,float Steering,bool bParkingBrake)
{
    Controls.throttle=FMath::Clamp(Throttle,0.f,1.f);
    Controls.brake=FMath::Clamp(Brake,0.f,1.f);
    Controls.steer=FMath::Clamp(Steering,-1.f,1.f);
    Controls.parking=bParkingBrake;
}
void AOROMBmwM5CSPawn::SelectReverse(bool bReverse){Controls.reverse=bReverse;}
void AOROMBmwM5CSPawn::ConfigureMeshes(UStaticMesh* Chassis,UStaticMesh* FrontWheel,UStaticMesh* RearWheel)
{
    BodyMesh->SetStaticMesh(Chassis);
    WheelFL->SetStaticMesh(FrontWheel);
    WheelFR->SetStaticMesh(FrontWheel);
    WheelRL->SetStaticMesh(RearWheel);
    WheelRR->SetStaticMesh(RearWheel);
}
void AOROMBmwM5CSPawn::ResetVehiclePose(FVector CenterAboveGroundCm,float HeadingDegrees)
{
    Drive=OromBmw::Model{};
    SecondsPending=0.; VerticalMps=0.; bGrounded=false; bFloorInitialized=false; FloorUp=FVector::UpVector;
    LastLandingMps=0.; AirVelocityMps=FVector::ZeroVector;
    for(int32 i=0;i<4;++i) { WheelDegrees[i]=0.; WheelDegreesPerSecond[i]=0.; }
    FrontSteerDegrees[0]=FrontSteerDegrees[1]=0.;
    SetActorLocationAndRotation(CenterAboveGroundCm,FRotator(0.,HeadingDegrees,0.),false,nullptr,ETeleportType::TeleportPhysics);
}
float AOROMBmwM5CSPawn::GetSpeedKmh() const {return static_cast<float>(FMath::Sqrt(Drive.u*Drive.u+Drive.v*Drive.v)*3.6);}
float AOROMBmwM5CSPawn::GetEngineRPM() const {return static_cast<float>(Drive.rpm);}
int32 AOROMBmwM5CSPawn::GetDriveGear() const {return Drive.gear;}
bool AOROMBmwM5CSPawn::IsRoadSupported() const {return bGrounded;}
float AOROMBmwM5CSPawn::GetVerticalSpeedMps() const {return static_cast<float>(VerticalMps);}
float AOROMBmwM5CSPawn::GetSkidIntensity() const {return bGrounded?static_cast<float>(Drive.skidIntensity):0.f;}
float AOROMBmwM5CSPawn::GetLastLandingClosingSpeedMps() const {return static_cast<float>(LastLandingMps);}

AOROMBmwM5CSPawn::FSupport AOROMBmwM5CSPawn::ReadFloor(const FVector& Location,float Heading) const
{
    FSupport Out{};
    if (!GetWorld()) return Out;
    const FVector FlatF=HeadingVector(Heading);
    const FVector FlatR=FVector::CrossProduct(FVector::UpVector,FlatF);
    FCollisionQueryParams Params(SCENE_QUERY_STAT(OROMBmwGroundTrace),bTraceComplexGround,this);
    FVector SumNormal=FVector::ZeroVector;
    FHitResult Hits[4];
    int32 Count=0;
    for (const FVector2D& Offset:WheelOffsets) {
        const FVector Point=Location+FlatF*Offset.X+FlatR*Offset.Y;
        FHitResult Hit;
        if (!GetWorld()->LineTraceSingleByChannel(Hit,Point+FVector(0.,0.,64.),Point-FVector(0.,0.,120.),GroundChannel,Params) ||
            !Hit.bBlockingHit || Hit.ImpactNormal.Z<.69 || Hit.ImpactPoint.Z > Location.Z-21.)
            continue;
        Hits[Count++]=Hit;
        SumNormal+=Hit.ImpactNormal;
    }
    if (Count<2 || SumNormal.IsNearlyZero()) return Out;
    Out.Normal=SumNormal.GetSafeNormal();
    for(int32 i=0;i<Count;++i){
        const FVector Offset=Location-Hits[i].ImpactPoint;
        Out.CenterFloorZ+=Hits[i].ImpactPoint.Z-(Offset.X*Out.Normal.X+Offset.Y*Out.Normal.Y)/Out.Normal.Z;
    }
    Out.CenterFloorZ/=Count;
    Out.bFound=true;
    return Out;
}

void AOROMBmwM5CSPawn::Tick(float DeltaSeconds)
{
    Super::Tick(DeltaSeconds);
    if (DeltaSeconds<=0.f) return;
    if (bPollKeyboardAndGamepad) {
        if (const APlayerController* PC=Cast<APlayerController>(GetController())) {
            const auto Down=[PC](const FKey& Key) {return PC->IsInputKeyDown(Key);};
            float Gas=(Down(EKeys::W)||Down(EKeys::Up))?1.f:PC->GetInputAnalogKeyState(EKeys::Gamepad_RightTriggerAxis);
            float Brake=(Down(EKeys::S)||Down(EKeys::Down))?1.f:PC->GetInputAnalogKeyState(EKeys::Gamepad_LeftTriggerAxis);
            const float Steer=FMath::Max(-1.f,FMath::Min(1.f,static_cast<float>(Down(EKeys::D)||Down(EKeys::Right))-static_cast<float>(Down(EKeys::A)||Down(EKeys::Left))+PC->GetInputAnalogKeyState(EKeys::Gamepad_LeftX)));
#if PLATFORM_ANDROID || PLATFORM_IOS
            // The on-screen right stick acts as the accelerator/brake axis.
            const float PedalStick=PC->GetInputAnalogKeyState(EKeys::Gamepad_RightY);
            Gas=FMath::Max(Gas,FMath::Max(0.f,(PedalStick-.12f)/.88f));
            Brake=FMath::Max(Brake,FMath::Max(0.f,(-PedalStick-.12f)/.88f));
#endif
            SetDriveInputs(Gas,Brake,Steer,Down(EKeys::SpaceBar)||Down(EKeys::Gamepad_FaceButton_Bottom));
            const bool bReverseKey=Down(EKeys::R)||Down(EKeys::Gamepad_FaceButton_Right);
            if (bReverseKey&&!bPreviousReverseKey) SelectReverse(!Controls.reverse);
            bPreviousReverseKey=bReverseKey;
        }
    }
    AdvanceChassis(FMath::Min(DeltaSeconds,.085f));
    UpdateWheelTransforms(DeltaSeconds);
}

void AOROMBmwM5CSPawn::AdvanceChassis(float DeltaSeconds)
{
    const FVector Position=GetActorLocation();
    const double StartHeading=GetActorRotation().Yaw;
    double Heading=StartHeading;
    const FSupport AtStart=ReadFloor(Position,StartHeading);
    if(!bFloorInitialized) {
        bFloorInitialized=true;
        bGrounded=AtStart.bFound && std::abs(AtStart.CenterFloorZ+CenterHeightCm-Position.Z)<1.;
        if (bGrounded) FloorUp=AtStart.Normal;
    }
    const bool bStartedGrounded=bGrounded;
    const FVector ContactUp=bStartedGrounded && AtStart.bFound?AtStart.Normal:FloorUp;
    const auto InitialForward=OrientationForward(Heading,ContactUp);
    const auto InitialRight=FVector::CrossProduct(ContactUp,InitialForward);
    Controls.grade=FMath::Asin(InitialForward.Z);
    Controls.bank=FMath::Asin(InitialRight.Z);
    Controls.surfaceGrip=RoadGripScale;

    // Predict driven travel with a copy; if the next footprint cannot support this
    // path, discard tyre impulses for this interval and take off at the previous
    // road velocity instead. Do not apply throttle, braking or steering in flight.
    const OromBmw::Model Prior=Drive;
    OromBmw::Model Trial=Drive;
    SecondsPending+=DeltaSeconds;
    FVector Delta=FVector::ZeroVector;
    double FrameWheelDegrees[4]{}, TrialSteer[2]{};
    double DynamicDt=0.;
    constexpr auto Step=OromBmw::Model::stepSeconds;
    while(SecondsPending+1.e-8>=Step) {
        SecondsPending-=Step;
        if (!bStartedGrounded) continue;
        const auto Motion=Trial.Step(Controls);
        const double HeadingChange=FMath::RadiansToDegrees(Motion.yawRadians);
        const auto Forward=OrientationForward(Heading+HeadingChange*.5,ContactUp);
        const auto Right=FVector::CrossProduct(ContactUp,Forward);
        Delta+=(Forward*Motion.forwardM+Right*Motion.rightM)*CmPerM;
        Heading+=HeadingChange;
        DynamicDt+=Step;
        TrialSteer[0]=FMath::RadiansToDegrees(Motion.steerRadians[0]);
        TrialSteer[1]=FMath::RadiansToDegrees(Motion.steerRadians[1]);
        for (int32 i=0;i<4;++i) FrameWheelDegrees[i]+=FMath::RadiansToDegrees(Motion.wheelRadians[i]);
    }

    // Grounded distance and road forecast must span the same fixed-step time.
    // Render frames faster than the physics tick must not create false takeoffs uphill.
    if(bStartedGrounded && DynamicDt<=0.) return;
    const double SimDt=bStartedGrounded?DynamicDt:DeltaSeconds;
    const auto SurfaceVelocityAtStart=InitialForward*Prior.u+InitialRight*Prior.v;
    // Use the vertical velocity already established by last confirmed contact,
    // not a newly sampled downhill normal or a speed-based scripted kick.
    const OromBmw::FlightState InitialFlight{Position.Z/CmPerM,VerticalMps,bStartedGrounded};
    const auto SampleTarget = [&](const FVector& Displacement,double NewHeading,
                                  const FVector& PrevVelocity,FSupport& Found) {
        Found=ReadFloor(Position+FVector(Displacement.X,Displacement.Y,0.),NewHeading);
        if(!Found.bFound) return OromBmw::RoadSample{};
        // ddz/dt from the local plane gradient at the arriving footprint.
        const double TangentZ=-(PrevVelocity.X*Found.Normal.X+PrevVelocity.Y*Found.Normal.Y)/Found.Normal.Z;
        return OromBmw::RoadSample{true,(Found.CenterFloorZ+CenterHeightCm)/CmPerM,TangentZ};
    };
    FSupport Target;
    if(!bStartedGrounded) Delta=AirVelocityMps*(SimDt*CmPerM);
    const auto TrialVelocity=bStartedGrounded?
        OrientationForward(Heading,ContactUp)*Trial.u+FVector::CrossProduct(ContactUp,OrientationForward(Heading,ContactUp))*Trial.v:AirVelocityMps;
    auto Flight=OromBmw::StepRoadFlight(InitialFlight,SampleTarget(Delta,Heading,TrialVelocity,Target),SimDt);
    if(Flight.launched) {
        AirVelocityMps=FVector(SurfaceVelocityAtStart.X,SurfaceVelocityAtStart.Y,0.);
        Delta=AirVelocityMps*(SimDt*CmPerM);
        Heading=StartHeading;
        // The driven candidate already proved it cannot stay supported; check the
        // actual ballistic destination for a landing rather than restoring tyre force.
        auto FreeStart=InitialFlight;
        FreeStart.grounded=false;
        Flight=OromBmw::StepRoadFlight(FreeStart,SampleTarget(Delta,Heading,AirVelocityMps,Target),SimDt);
    }
    else if(bStartedGrounded && DynamicDt>0.) {
        Drive=Trial;
        FrontSteerDegrees[0]=TrialSteer[0]; FrontSteerDegrees[1]=TrialSteer[1];
        for(int32 i=0;i<4;++i) WheelDegreesPerSecond[i]=FrameWheelDegrees[i]/DynamicDt;
    }
    bGrounded=Flight.body.grounded;
    VerticalMps=Flight.body.vz;
    if(Flight.landed) LastLandingMps=Flight.landingImpact;
    if(!bStartedGrounded || !bGrounded) {
        const double Damping=FMath::Exp(-static_cast<double>(DeltaSeconds)*.18);
        for(int32 i=0;i<4;++i) {
            FrameWheelDegrees[i]=WheelDegreesPerSecond[i]*DeltaSeconds;
            WheelDegreesPerSecond[i]*=Damping;
        }
        Drive.skidIntensity=0.;
        Drive.yawRate*=FMath::Exp(-static_cast<double>(DeltaSeconds)*1.1);
    }
    if(bGrounded && Target.bFound) {
        FloorUp=FMath::VInterpTo(FloorUp,Target.Normal,DeltaSeconds,16.f).GetSafeNormal();
        if(!bStartedGrounded) {
            const auto F=OrientationForward(Heading,Target.Normal);
            const auto R=FVector::CrossProduct(Target.Normal,F);
            const auto In=FVector(AirVelocityMps.X,AirVelocityMps.Y,InitialFlight.vz);
            Drive.u=FVector::DotProduct(In,F);
            Drive.v=FVector::DotProduct(In,R);
        }
    } else {
        // Hold actual takeoff orientation initially; don't turn flight into a scripted trick.
        FloorUp=FMath::VInterpTo(FloorUp,FVector::UpVector,DeltaSeconds,.8f).GetSafeNormal();
    }
    Delta.Z=Flight.body.z*CmPerM-Position.Z;
    const auto Forward=OrientationForward(Heading,FloorUp);
    const auto Right=FVector::CrossProduct(FloorUp,Forward);
    FHitResult Hit;
    AddActorWorldOffset(Delta,true,&Hit);
    if(Hit.bBlockingHit) {
        if(Hit.ImpactNormal.Z>.67 && VerticalMps<0.) VerticalMps=0.;
        if(Hit.ImpactNormal.Z<.57) {
            const FVector Normal=Hit.ImpactNormal;
            const auto Vel=bGrounded? Forward*Drive.u+Right*Drive.v : AirVelocityMps;
            const auto Tangent=Vel-Normal*FMath::Min(0.,FVector::DotProduct(Vel,Normal));
            Drive.u=FVector::DotProduct(Tangent,Forward)*.52;
            Drive.v=FVector::DotProduct(Tangent,Right)*.52;
            if(!bGrounded) AirVelocityMps=FVector(Tangent.X,Tangent.Y,0.)*.52;
            Drive.yawRate*=.42;
            for(double& Angle: FrameWheelDegrees) Angle*=Hit.Time;
        }
        if(Hit.Time<.98 && Hit.ImpactNormal.Z<.66) {
            // Predicted support behind an obstacle doesn't apply at the swept endpoint.
            const auto Actual=ReadFloor(GetActorLocation(),Heading);
            bGrounded=Actual.bFound && FMath::Abs(Actual.CenterFloorZ+CenterHeightCm-GetActorLocation().Z)<8.;
            if (bGrounded) VerticalMps=0.;
        }
    }
    for (int32 i=0;i<4;++i) WheelDegrees[i]=FMath::Fmod(WheelDegrees[i]+FrameWheelDegrees[i],360.);
    const auto DesiredOrientation=FRotationMatrix::MakeFromXZ(Forward,FloorUp).ToQuat();
    // UE sweeps translation but not rotation. Refuse a new orientation if it starts
    // intersecting static or moving geometry at the accepted end point.
    const FCollisionQueryParams TurnParams(SCENE_QUERY_STAT(OROMBmwTurnClearance),false,this);
    if(GetWorld() && !GetWorld()->OverlapBlockingTestByProfile(GetActorLocation(),DesiredOrientation,
        ChassisCollision->GetCollisionProfileName(),FCollisionShape::MakeBox(ChassisCollision->GetScaledBoxExtent()),TurnParams))
    {
        SetActorRotation(DesiredOrientation);
    }
    else { Drive.yawRate*=.5; }
}

void AOROMBmwM5CSPawn::UpdateWheelTransforms(float DeltaSeconds)
{
    PivotFL->SetRelativeRotation(FRotator(0.,FrontSteerDegrees[0],0.));
    PivotFR->SetRelativeRotation(FRotator(0.,FrontSteerDegrees[1],0.));
    UStaticMeshComponent* WheelMeshes[] = {WheelFL,WheelFR,WheelRL,WheelRR};
    for(int32 i=0;i<4;++i) {
        // Mesh axle points along +Y. Rotate both sides around the shared physical axle.
        const auto Spin=FQuat(FVector::RightVector,FMath::DegreesToRadians(WheelDegrees[i]));
        // Source rim's finished face convention: native wheel asset outward face on +Y.
        const auto Face=(i%2)==0?FQuat(FVector::UpVector,PI):FQuat::Identity;
        WheelMeshes[i]->SetRelativeRotation(Spin*Face);
    }
    const double G=OromBmw::Specs::gravity;
    const double Pitch=bGrounded?FMath::Clamp(Drive.ax/G*2.5,-2.8,2.4):0.;
    const double Roll=bGrounded?FMath::Clamp(Drive.u*Drive.yawRate/G*(-3.3),-3.7,3.7):0.;
    BodyPose->SetRelativeRotation(FMath::RInterpTo(BodyPose->GetRelativeRotation(),FRotator(Pitch,0.,Roll),DeltaSeconds,6.5f));
}

AOROMBmwDriveGameMode::AOROMBmwDriveGameMode()
{
    DefaultPawnClass=AOROMBmwM5CSPawn::StaticClass();
}
