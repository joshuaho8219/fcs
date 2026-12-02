#!/usr/bin/env python3
"""Generates Still.xcodeproj from the files on disk.

Run from the repository root after adding or removing Swift files:

    python3 scripts/generate_xcodeproj.py

IDs are derived from paths, so regenerating an unchanged tree is a no-op.
"""
import hashlib
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJECT = os.path.join(ROOT, "Still.xcodeproj")
APP = "Still"
TESTS = "StillTests"
DEPLOYMENT_TARGET = "17.0"


def oid(*parts):
    return hashlib.md5("/".join(parts).encode()).hexdigest()[:24].upper()


def q(value):
    """Quotes a pbxproj string when needed."""
    if value and all(c.isalnum() or c in "._/" for c in value) and not value.startswith("."):
        return value
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def swift_files(folder):
    out = []
    for dirpath, _, files in os.walk(os.path.join(ROOT, folder)):
        for f in sorted(files):
            if f.endswith(".swift"):
                out.append(os.path.relpath(os.path.join(dirpath, f), ROOT))
    return sorted(out)


app_sources = swift_files(APP)
test_sources = swift_files(TESTS)

objects = {}  # id -> (isa, body lines)


def add(obj_id, isa, fields):
    objects[obj_id] = (isa, fields)


# ---- File references and groups -------------------------------------------------

def file_type(path):
    if path.endswith(".swift"):
        return "sourcecode.swift"
    if path.endswith(".xcassets"):
        return "folder.assetcatalog"
    if path.endswith(".plist"):
        return "text.plist.xml"
    if path.endswith(".xcconfig"):
        return "text.xcconfig"
    return "text"


file_refs = {}


def file_ref(path):
    if path not in file_refs:
        ref = oid("ref", path)
        file_refs[path] = ref
        add(ref, "PBXFileReference", [
            ("lastKnownFileType", file_type(path)),
            ("path", q(os.path.basename(path))),
            ("sourceTree", '"<group>"'),
        ])
    return file_refs[path]


groups = {}


def group_for(dir_path):
    """Returns the group ID for a repo-relative directory, creating parents."""
    if dir_path in groups:
        return groups[dir_path]
    gid = oid("group", dir_path)
    groups[dir_path] = gid
    add(gid, "PBXGroup", [("children", []), ("path", q(os.path.basename(dir_path))), ("sourceTree", '"<group>"')])
    parent = os.path.dirname(dir_path)
    if parent:
        group_children(group_for(parent)).append(gid)
    else:
        main_children.append(gid)
    return gid


def group_children(gid):
    for key, value in objects[gid][1]:
        if key == "children":
            return value
    raise KeyError(gid)


main_group = oid("group", "<main>")
main_children = []
products_group = oid("group", "<products>")

all_files = app_sources + test_sources + [
    "Still/Assets.xcassets",
    "Still/Info.plist",
    "Config/Signing.xcconfig",
]
for path in all_files:
    gid = group_for(os.path.dirname(path))
    group_children(gid).append(file_ref(path))

# Sort children: groups first, then files, each alphabetically.
def sort_key(child):
    isa, fields = objects[child]
    name = dict(fields).get("path", "")
    return (0 if isa == "PBXGroup" else 1, name.strip('"').lower())

for gid in groups.values():
    group_children(gid).sort(key=sort_key)

app_product = oid("product", APP)
test_product = oid("product", TESTS)
add(app_product, "PBXFileReference", [
    ("explicitFileType", "wrapper.application"), ("includeInIndex", "0"),
    ("path", f"{APP}.app"), ("sourceTree", "BUILT_PRODUCTS_DIR")])
add(test_product, "PBXFileReference", [
    ("explicitFileType", "wrapper.cfbundle"), ("includeInIndex", "0"),
    ("path", f"{TESTS}.xctest"), ("sourceTree", "BUILT_PRODUCTS_DIR")])
add(products_group, "PBXGroup", [("children", [app_product, test_product]), ("name", "Products"), ("sourceTree", '"<group>"')])

ordered_main = [groups[d] for d in ("Still", "StillTests", "Config") if d in groups] + [products_group]
add(main_group, "PBXGroup", [("children", ordered_main), ("sourceTree", '"<group>"')])

# ---- Build phases ----------------------------------------------------------------

def build_file(target, path):
    bid = oid("build", target, path)
    add(bid, "PBXBuildFile", [("fileRef", file_ref(path))])
    return bid


app_sources_phase = oid("phase", APP, "sources")
app_resources_phase = oid("phase", APP, "resources")
app_frameworks_phase = oid("phase", APP, "frameworks")
test_sources_phase = oid("phase", TESTS, "sources")
test_resources_phase = oid("phase", TESTS, "resources")
test_frameworks_phase = oid("phase", TESTS, "frameworks")

phase_common = [("buildActionMask", "2147483647"), ("runOnlyForDeploymentPostprocessing", "0")]
add(app_sources_phase, "PBXSourcesBuildPhase", [phase_common[0], ("files", [build_file(APP, p) for p in app_sources]), phase_common[1]])
add(app_resources_phase, "PBXResourcesBuildPhase", [phase_common[0], ("files", [build_file(APP, "Still/Assets.xcassets")]), phase_common[1]])
add(app_frameworks_phase, "PBXFrameworksBuildPhase", [phase_common[0], ("files", []), phase_common[1]])
add(test_sources_phase, "PBXSourcesBuildPhase", [phase_common[0], ("files", [build_file(TESTS, p) for p in test_sources]), phase_common[1]])
add(test_resources_phase, "PBXResourcesBuildPhase", [phase_common[0], ("files", []), phase_common[1]])
add(test_frameworks_phase, "PBXFrameworksBuildPhase", [phase_common[0], ("files", []), phase_common[1]])

# ---- Build configurations --------------------------------------------------------

project_common = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_CXX_LANGUAGE_STANDARD": '"gnu++20"',
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
    "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE",
    "COPY_PHASE_STRIP": "NO",
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "GCC_NO_COMMON_BLOCKS": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
    "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES",
    "MTL_FAST_MATH": "YES",
    "SDKROOT": "iphoneos",
    "SWIFT_VERSION": "5.0",
}
project_debug = dict(project_common, **{
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_TESTABILITY": "YES",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": '("DEBUG=1", "$(inherited)")',
    "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
    "ONLY_ACTIVE_ARCH": "YES",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": '"DEBUG $(inherited)"',
    "SWIFT_OPTIMIZATION_LEVEL": '"-Onone"',
})
project_release = dict(project_common, **{
    "DEBUG_INFORMATION_FORMAT": '"dwarf-with-dsym"',
    "ENABLE_NS_ASSERTIONS": "NO",
    "MTL_ENABLE_DEBUG_INFO": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
    "VALIDATE_PRODUCT": "YES",
})

app_settings = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": '"$(STILL_DEVELOPMENT_TEAM)"',
    "ENABLE_PREVIEWS": "YES",
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": "Still/Info.plist",
    "INFOPLIST_KEY_CFBundleDisplayName": "Still",
    "INFOPLIST_KEY_LSApplicationCategoryType": '"public.app-category.productivity"',
    "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
    "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES",
    "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations": "UIInterfaceOrientationPortrait",
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks")',
    "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": '"$(STILL_BUNDLE_ID_PREFIX).still"',
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SUPPORTED_PLATFORMS": '"iphoneos iphonesimulator"',
    "SUPPORTS_MACCATALYST": "NO",
    "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "TARGETED_DEVICE_FAMILY": "1",
}
test_settings = {
    "BUNDLE_LOADER": '"$(TEST_HOST)"',
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": '"$(STILL_DEVELOPMENT_TEAM)"',
    "GENERATE_INFOPLIST_FILE": "YES",
    "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": '"$(STILL_BUNDLE_ID_PREFIX).still.tests"',
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "TARGETED_DEVICE_FAMILY": "1",
    "TEST_HOST": '"$(BUILT_PRODUCTS_DIR)/Still.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/Still"',
}

xcconfig_ref = file_ref("Config/Signing.xcconfig")


def config_list(owner, debug, release, base=None):
    ids = []
    for name, settings in (("Debug", debug), ("Release", release)):
        cid = oid("config", owner, name)
        fields = []
        if base:
            fields.append(("baseConfigurationReference", base))
        fields.append(("buildSettings", settings))
        fields.append(("name", name))
        add(cid, "XCBuildConfiguration", fields)
        ids.append(cid)
    lid = oid("configlist", owner)
    add(lid, "XCConfigurationList", [
        ("buildConfigurations", ids),
        ("defaultConfigurationIsVisible", "0"),
        ("defaultConfigurationName", "Release"),
    ])
    return lid


project_configs = config_list("project", project_debug, project_release, base=xcconfig_ref)
app_configs = config_list(APP, app_settings, app_settings, base=xcconfig_ref)
test_configs = config_list(TESTS, test_settings, test_settings, base=xcconfig_ref)

# ---- Targets ---------------------------------------------------------------------

app_target = oid("target", APP)
test_target = oid("target", TESTS)
project_id = oid("project")
proxy = oid("proxy", TESTS)
dependency = oid("dependency", TESTS)

add(app_target, "PBXNativeTarget", [
    ("buildConfigurationList", app_configs),
    ("buildPhases", [app_sources_phase, app_frameworks_phase, app_resources_phase]),
    ("buildRules", []),
    ("dependencies", []),
    ("name", APP),
    ("productName", APP),
    ("productReference", app_product),
    ("productType", '"com.apple.product-type.application"'),
])
add(proxy, "PBXContainerItemProxy", [
    ("containerPortal", project_id),
    ("proxyType", "1"),
    ("remoteGlobalIDString", app_target),
    ("remoteInfo", APP),
])
add(dependency, "PBXTargetDependency", [("target", app_target), ("targetProxy", proxy)])
add(test_target, "PBXNativeTarget", [
    ("buildConfigurationList", test_configs),
    ("buildPhases", [test_sources_phase, test_frameworks_phase, test_resources_phase]),
    ("buildRules", []),
    ("dependencies", [dependency]),
    ("name", TESTS),
    ("productName", TESTS),
    ("productReference", test_product),
    ("productType", '"com.apple.product-type.bundle.unit-test"'),
])
add(project_id, "PBXProject", [
    ("attributes", {
        "BuildIndependentTargetsInParallel": "1",
        "LastSwiftUpdateCheck": "1600",
        "LastUpgradeCheck": "1600",
        "TargetAttributes": {
            app_target: {"CreatedOnToolsVersion": "16.0"},
            test_target: {"CreatedOnToolsVersion": "16.0", "TestTargetID": app_target},
        },
    }),
    ("buildConfigurationList", project_configs),
    ("compatibilityVersion", '"Xcode 14.0"'),
    ("developmentRegion", "en"),
    ("hasScannedForEncodings", "0"),
    ("knownRegions", ["en", "Base"]),
    ("mainGroup", main_group),
    ("productRefGroup", products_group),
    ("projectDirPath", '""'),
    ("projectRoot", '""'),
    ("targets", [app_target, test_target]),
])

# ---- Serialization ---------------------------------------------------------------

def render(value, indent):
    pad = "\t" * indent
    if isinstance(value, list):
        if not value:
            return "(\n" + pad + ")"
        inner = "".join(f"{pad}\t{render(v, indent + 1)},\n" for v in value)
        return "(\n" + inner + pad + ")"
    if isinstance(value, dict):
        inner = "".join(f"{pad}\t{k} = {render(v, indent + 1)};\n" for k, v in sorted(value.items()))
        return "{\n" + inner + pad + "}"
    return value


out = ["// !$*UTF8*$!", "{",
       "\tarchiveVersion = 1;", "\tclasses = {", "\t};", "\tobjectVersion = 60;", "\tobjects = {", ""]
for isa in sorted({isa for isa, _ in objects.values()}):
    out.append(f"/* Begin {isa} section */")
    for obj_id in sorted(i for i, (t, _) in objects.items() if t == isa):
        _, fields = objects[obj_id]
        lines = [f"\t\t{obj_id} = {{", f"\t\t\tisa = {isa};"]
        for key, value in fields:
            lines.append(f"\t\t\t{key} = {render(value, 3)};")
        lines.append("\t\t};")
        out.extend(lines)
    out.append(f"/* End {isa} section */")
    out.append("")
out += ["\t};", f"\trootObject = {project_id};", "}", ""]

os.makedirs(PROJECT, exist_ok=True)
with open(os.path.join(PROJECT, "project.pbxproj"), "w") as fh:
    fh.write("\n".join(out))

# Workspace and shared scheme so Product → Test runs StillTests.
ws_dir = os.path.join(PROJECT, "project.xcworkspace")
os.makedirs(ws_dir, exist_ok=True)
with open(os.path.join(ws_dir, "contents.xcworkspacedata"), "w") as fh:
    fh.write('<?xml version="1.0" encoding="UTF-8"?>\n<Workspace\n   version = "1.0">\n'
             '   <FileRef\n      location = "self:">\n   </FileRef>\n</Workspace>\n')

scheme_dir = os.path.join(PROJECT, "xcshareddata", "xcschemes")
os.makedirs(scheme_dir, exist_ok=True)


def buildable(target_id, name, product):
    return (f'<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{target_id}" '
            f'BuildableName = "{product}" BlueprintName = "{name}" ReferencedContainer = "container:Still.xcodeproj">'
            '</BuildableReference>')


scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1600" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            {buildable(app_target, APP, APP + ".app")}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES" shouldAutocreateTestPlan = "YES">
      <Testables>
         <TestableReference skipped = "NO">
            {buildable(test_target, TESTS, TESTS + ".xctest")}
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {buildable(app_target, APP, APP + ".app")}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {buildable(app_target, APP, APP + ".app")}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
'''
with open(os.path.join(scheme_dir, f"{APP}.xcscheme"), "w") as fh:
    fh.write(scheme)

print(f"Wrote {PROJECT} with {len(app_sources)} app and {len(test_sources)} test sources.")
