"""Generate a dependency-free OpenStep .pbxproj. Run in the source directory."""

from pathlib import Path
import hashlib, json

name = "AsphaltHorizon"
out = Path(name + ".xcodeproj")
scheme = out / "xcshareddata/xcschemes"
scheme.mkdir(exist_ok=True, parents=True)


def uid(s):
    return hashlib.sha256(s.encode()).hexdigest().upper()[:24]


def q(x):
    return json.dumps(str(x), ensure_ascii=False)


objects = {}


def object(key, isa, **values):
    key = uid(key)
    assert key not in objects
    objects[key] = dict(isa=isa, **values)
    return key


def encode(value):
    if isinstance(value, dict):
        return (
            "{ "
            + " ".join(str(k) + " = " + encode(v) + ";" for k, v in value.items())
            + " }"
        )
    if isinstance(value, list):
        return "(" + "".join(encode(i) + ", " for i in value) + ")"
    return str(value)


def settings(**values):
    return {k: q(v) for k, v in values.items()}


kinds = {
    "swift": "sourcecode.swift",
    "metal": "sourcecode.metal",
    "mesh": "file",
    "jpg": "image.jpeg",
    "png": "image.png",
    "plist": "text.plist.xml",
    "xcassets": "folder.assetcatalog",
    "xcprivacy": "text.xml",
    "usdz": "file.usdz",
    "scn": "file",
    "txt": "text",
}
groups = []
sources = []
assets = []
for base in [
    "App",
    "CoreEngine",
    "Physics",
    "WorldStreaming",
    "Vehicles",
    "UI",
    "Shaders",
    "Resources",
]:
    children = []
    for f in sorted(Path(base).iterdir()):
        ext = f.suffix[1:]
        if ext not in kinds:
            continue
        ref = object(
            str(f),
            "PBXFileReference",
            lastKnownFileType=kinds[ext],
            path=q(f.name),
            sourceTree='"<group>"',
        )
        children.append(ref)
        if ext != "plist":
            (sources if ext in ("swift", "metal") else assets).append(
                object("build" + str(f), "PBXBuildFile", fileRef=ref)
            )
    groups.append(
        object(base, "PBXGroup", children=children, path=base, sourceTree='"<group>"')
    )
app = object(
    "app",
    "PBXFileReference",
    explicitFileType="wrapper.application",
    includeInIndex=0,
    path=name + ".app",
    sourceTree="BUILT_PRODUCTS_DIR",
)
products = object(
    "products", "PBXGroup", children=[app], name="Products", sourceTree='"<group>"'
)
main = object("main", "PBXGroup", children=groups + [products], sourceTree='"<group>"')
phases = [
    object(
        "phase" + p,
        "PBX" + p + "BuildPhase",
        buildActionMask=2147483647,
        files=files,
        runOnlyForDeploymentPostprocessing=0,
    )
    for p, files in [("Sources", sources), ("Frameworks", []), ("Resources", assets)]
]


def configs(root):
    conf = []
    for c in ("Debug", "Release"):
        debug = c == "Debug"
        if root == "project":
            b = settings(
                SDKROOT="iphoneos",
                IPHONEOS_DEPLOYMENT_TARGET="17.0",
                SWIFT_VERSION="5.0",
                CLANG_ENABLE_MODULES="YES",
                CLANG_ENABLE_OBJC_ARC="YES",
                DEBUG_INFORMATION_FORMAT="dwarf" if debug else "dwarf-with-dsym",
                MTL_ENABLE_DEBUG_INFO="INCLUDE_SOURCE" if debug else "NO",
                MTL_FAST_MATH="YES",
                SWIFT_OPTIMIZATION_LEVEL="-Onone" if debug else "-O",
                SWIFT_COMPILATION_MODE="singlefile" if debug else "wholemodule",
                ONLY_ACTIVE_ARCH="YES" if debug else "NO",
                ENABLE_TESTABILITY="YES" if debug else "NO",
                SWIFT_ACTIVE_COMPILATION_CONDITIONS=(
                    "DEBUG $(inherited)" if debug else "$(inherited)"
                ),
            )
        else:
            b = settings(
                PRODUCT_NAME="$(TARGET_NAME)",
                PRODUCT_BUNDLE_IDENTIFIER="dev.hinode.AsphaltHorizon",
                MARKETING_VERSION="0.2.0",
                CURRENT_PROJECT_VERSION=2,
                CODE_SIGN_STYLE="Automatic",
                TARGETED_DEVICE_FAMILY=1,
                INFOPLIST_FILE="App/Info.plist",
                GENERATE_INFOPLIST_FILE="NO",
                SUPPORTED_PLATFORMS="iphoneos iphonesimulator",
                SUPPORTS_MACCATALYST="NO",
                ASSETCATALOG_COMPILER_APPICON_NAME="AppIcon",
                LD_RUNPATH_SEARCH_PATHS="$(inherited) @executable_path/Frameworks",
                SWIFT_EMIT_LOC_STRINGS="NO",
                SKIP_INSTALL="NO",
            )
        conf.append(object(root + c, "XCBuildConfiguration", buildSettings=b, name=c))
    return object(
        root + "conf",
        "XCConfigurationList",
        buildConfigurations=conf,
        defaultConfigurationIsVisible=0,
        defaultConfigurationName="Release",
    )


target = object(
    "target",
    "PBXNativeTarget",
    buildConfigurationList=configs("target"),
    buildPhases=phases,
    buildRules=[],
    dependencies=[],
    name=name,
    productName=name,
    productReference=app,
    productType=q("com.apple.product-type.application"),
)
project = object(
    "project",
    "PBXProject",
    attributes={
        "BuildIndependentTargetsInParallel": "YES",
        "LastUpgradeCheck": 1600,
        "TargetAttributes": {target: {"CreatedOnToolsVersion": "16.0"}},
    },
    buildConfigurationList=configs("project"),
    compatibilityVersion=q("Xcode 14.0"),
    developmentRegion="ru",
    hasScannedForEncodings=0,
    knownRegions=["ru", "en", "Base"],
    mainGroup=main,
    productRefGroup=products,
    projectDirPath='""',
    projectRoot='""',
    targets=[target],
)
with (out / "project.pbxproj").open("w") as f:
    f.write(
        "// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {};\n\tobjectVersion = 56;\n\tobjects = {\n"
    )
    for k, v in objects.items():
        f.write("\t\t" + k + " = " + encode(v) + ";\n")
    f.write("\t};\n\trootObject = " + project + ";\n}\n")
ref = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="{name}.app" BlueprintName="{name}" ReferencedContainer="container:{name}.xcodeproj"/>'
(scheme / (name + ".xcscheme")).write_text(f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
 <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
  <BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
   {ref}
  </BuildActionEntry></BuildActionEntries>
 </BuildAction>
 <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB"><Testables/></TestAction>
 <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" allowLocationSimulation="YES">
  <BuildableProductRunnable runnableDebuggingMode="0">{ref}</BuildableProductRunnable>
 </LaunchAction>
 <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" useCustomWorkingDirectory="NO">
  <BuildableProductRunnable runnableDebuggingMode="0">{ref}</BuildableProductRunnable>
 </ProfileAction>
 <AnalyzeAction buildConfiguration="Debug"/>
 <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
""")
