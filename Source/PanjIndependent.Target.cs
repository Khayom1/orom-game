using UnrealBuildTool;

public class PanjIndependentTarget : TargetRules
{
    public PanjIndependentTarget(TargetInfo Target) : base(Target)
    {
        Type = TargetType.Game;
        DefaultBuildSettings = BuildSettingsVersion.Latest;
        ExtraModuleNames.Add("PanjIndependent");
    }
}
