using UnrealBuildTool;

public class OROMPanjPreviewTarget : TargetRules
{
    public OROMPanjPreviewTarget(TargetInfo Target) : base(Target)
    {
        Type = TargetType.Game;
        DefaultBuildSettings = BuildSettingsVersion.Latest;
        IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
        ExtraModuleNames.Add("OROMPanjPreview");
    }
}
