using UnrealBuildTool;

public class PanjIndependentEditorTarget : TargetRules
{
    public PanjIndependentEditorTarget(TargetInfo Target) : base(Target)
    {
        Type = TargetType.Editor;
        DefaultBuildSettings = BuildSettingsVersion.Latest;
        ExtraModuleNames.Add("PanjIndependent");
    }
}
