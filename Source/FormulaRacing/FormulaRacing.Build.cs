using UnrealBuildTool;

public class FormulaRacing : ModuleRules
{
    public FormulaRacing(ReadOnlyTargetRules Target) : base(Target)
    {
        PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
        PublicDependencyModuleNames.AddRange(new string[] {
            "Core", "CoreUObject", "Engine", "InputCore", "EnhancedInput",
            "AIModule", "UMG", "Slate", "SlateCore"
        });
    }
}