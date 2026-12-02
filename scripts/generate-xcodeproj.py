#!/usr/bin/env python3
"""Generate PreviewPlus.xcodeproj and shared PreviewPlus scheme."""

from __future__ import annotations

import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJ_DIR = ROOT / "PreviewPlus.xcodeproj"
SCHEMES_DIR = PROJ_DIR / "xcshareddata" / "xcschemes"


def oid(seed: str) -> str:
    """Deterministic 24-hex-char PBX object ID."""
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()


def q(value: str) -> str:
    if not value:
        return '""'
    safe = set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_./")
    if all(ch in safe for ch in value) and not value.startswith("."):
        return value
    escaped = value.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def visible_files(base: Path) -> list[Path]:
    """Return non-hidden files recursively under base."""
    return [
        p
        for p in base.rglob("*")
        if p.is_file() and not any(part.startswith(".") for part in p.relative_to(base).parts)
    ]


def main() -> None:
    PROJ_DIR.mkdir(parents=True, exist_ok=True)
    SCHEMES_DIR.mkdir(parents=True, exist_ok=True)

    # Collect relative paths for exceptions & explicit references
    sample_files = sorted(
        p.relative_to(ROOT / "HostApp").as_posix()
        for p in visible_files(ROOT / "HostApp" / "Resources" / "Samples")
    )
    host_exceptions = sorted([
        "Info.plist",
        "PreviewPlus.entitlements",
        *sample_files,
    ])

    vendor_dir = ROOT / "Extensions" / "MarkdownQuickLook" / "Vendor"
    vendor_files = sorted(
        p.relative_to(ROOT).as_posix()
        for p in visible_files(vendor_dir)
    )
    md_vendor_exceptions = sorted([
        "Info.plist",
        "MarkdownQuickLook.entitlements",
        *[
            p.relative_to(ROOT / "Extensions" / "MarkdownQuickLook").as_posix()
            for p in visible_files(vendor_dir)
        ],
    ])

    # Engine / rendering files compiled directly into PreviewPlusTests
    test_extra_sources = sorted([
        *(
            p.relative_to(ROOT).as_posix()
            for p in (ROOT / "Extensions" / "CodeQuickLook" / "Engine").glob("*.swift")
        ),
        *(
            p.relative_to(ROOT).as_posix()
            for p in (ROOT / "Extensions" / "DataQuickLook" / "Engine").glob("*.swift")
        ),
        *(
            p.relative_to(ROOT).as_posix()
            for p in (ROOT / "Extensions" / "MarkdownQuickLook" / "Rendering").glob("*.swift")
        ),
    ])

    # Well-known IDs
    ID = {
        "project": oid("project"),
        "main_group": oid("main_group"),
        "products_group": oid("products_group"),
        "frameworks_group": oid("frameworks_group"),
        "resources_group": oid("resources_group"),
        "proj_cfg_list": oid("proj_cfg_list"),
        "proj_debug": oid("proj_debug"),
        "proj_release": oid("proj_release"),
        "version_xcconfig": oid("ref:Version.xcconfig"),
        "pkg_swift_markdown": oid("pkg:swift-markdown"),
        "pkg_prod_markdown_ext": oid("pkg_prod:Markdown:ext"),
        "pkg_prod_markdown_test": oid("pkg_prod:Markdown:test"),
        # System frameworks
        "fw_quartz": oid("sysfw:Quartz"),
        "fw_webkit": oid("sysfw:WebKit"),
        # Targets
        "t_core": oid("target:PreviewCore"),
        "t_archive": oid("target:ArchiveFolderQuickLook"),
        "t_markdown": oid("target:MarkdownQuickLook"),
        "t_code": oid("target:CodeQuickLook"),
        "t_data": oid("target:DataQuickLook"),
        "t_app": oid("target:PreviewPlus"),
        "t_tests": oid("target:PreviewPlusTests"),
        # Products
        "p_core": oid("product:PreviewCore.framework"),
        "p_archive": oid("product:ArchiveFolderQuickLook.appex"),
        "p_markdown": oid("product:MarkdownQuickLook.appex"),
        "p_code": oid("product:CodeQuickLook.appex"),
        "p_data": oid("product:DataQuickLook.appex"),
        "p_app": oid("product:Preview Plus.app"),
        "p_tests": oid("product:PreviewPlusTests.xctest"),
        # Samples folder ref
        "ref_samples": oid("ref:HostApp/Resources/Samples"),
    }

    build_files: list[str] = []
    file_refs: list[str] = []
    container_proxies: list[str] = []
    target_deps: list[str] = []
    sync_exceptions: list[str] = []
    sync_groups: list[str] = []
    build_phases: list[str] = []
    native_targets: list[str] = []
    build_configs: list[str] = []
    cfg_lists: list[str] = []

    def add_build_file(bf_id: str, comment: str, file_ref: str | None = None, product_ref: str | None = None, attrs: list[str] | None = None) -> None:
        parts = ["isa = PBXBuildFile;"]
        if file_ref:
            parts.append(f"fileRef = {file_ref} /* {comment} */;")
        if product_ref:
            parts.append(f"productRef = {product_ref} /* {comment} */;")
        if attrs:
            attr_str = ", ".join(attrs) + ", "
            parts.append(f"settings = {{ATTRIBUTES = ({attr_str}); }};")
        build_files.append(f"\t\t{bf_id} /* {comment} */ = {{ {' '.join(parts)} }};")

    # Static refs
    file_refs.append(f"\t\t{ID['version_xcconfig']} /* Version.xcconfig */ = {{isa = PBXFileReference; lastKnownFileType = text.xcconfig; path = Version.xcconfig; sourceTree = \"<group>\"; }};")
    file_refs.append(f"\t\t{ID['fw_quartz']} /* Quartz.framework */ = {{isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = Quartz.framework; path = System/Library/Frameworks/Quartz.framework; sourceTree = SDKROOT; }};")
    file_refs.append(f"\t\t{ID['fw_webkit']} /* WebKit.framework */ = {{isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = WebKit.framework; path = System/Library/Frameworks/WebKit.framework; sourceTree = SDKROOT; }};")
    file_refs.append(f"\t\t{ID['ref_samples']} /* Samples */ = {{isa = PBXFileReference; lastKnownFileType = folder; name = Samples; path = HostApp/Resources/Samples; sourceTree = \"<group>\"; }};")

    # Product refs
    file_refs.append(f"\t\t{ID['p_core']} /* PreviewCore.framework */ = {{isa = PBXFileReference; explicitFileType = wrapper.framework; includeInIndex = 0; path = PreviewCore.framework; sourceTree = BUILT_PRODUCTS_DIR; }};")
    file_refs.append(f"\t\t{ID['p_archive']} /* ArchiveFolderQuickLook.appex */ = {{isa = PBXFileReference; explicitFileType = \"wrapper.app-extension\"; includeInIndex = 0; path = ArchiveFolderQuickLook.appex; sourceTree = BUILT_PRODUCTS_DIR; }};")
    file_refs.append(f"\t\t{ID['p_markdown']} /* MarkdownQuickLook.appex */ = {{isa = PBXFileReference; explicitFileType = \"wrapper.app-extension\"; includeInIndex = 0; path = MarkdownQuickLook.appex; sourceTree = BUILT_PRODUCTS_DIR; }};")
    file_refs.append(f"\t\t{ID['p_code']} /* CodeQuickLook.appex */ = {{isa = PBXFileReference; explicitFileType = \"wrapper.app-extension\"; includeInIndex = 0; path = CodeQuickLook.appex; sourceTree = BUILT_PRODUCTS_DIR; }};")
    file_refs.append(f"\t\t{ID['p_data']} /* DataQuickLook.appex */ = {{isa = PBXFileReference; explicitFileType = \"wrapper.app-extension\"; includeInIndex = 0; path = DataQuickLook.appex; sourceTree = BUILT_PRODUCTS_DIR; }};")
    file_refs.append(f"\t\t{ID['p_app']} /* Preview Plus.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = \"Preview Plus.app\"; sourceTree = BUILT_PRODUCTS_DIR; }};")
    file_refs.append(f"\t\t{ID['p_tests']} /* PreviewPlusTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = PreviewPlusTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};")

    # Vendor refs (shared by MarkdownQuickLook and PreviewPlusTests resources)
    vendor_ref_ids: list[tuple[str, str]] = []
    for vf in vendor_files:
        rid = oid(f"ref:{vf}")
        name = Path(vf).name
        ext = Path(vf).suffix
        ftype = {
            ".js": "sourcecode.javascript",
            ".css": "text.css",
            ".txt": "text",
            ".md": "net.daringfireball.markdown",
        }.get(ext, "text")
        file_refs.append(f"\t\t{rid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; name = {q(name)}; path = {q(vf)}; sourceTree = \"<group>\"; }};")
        vendor_ref_ids.append((rid, name))

    # Extra source refs for PreviewPlusTests
    test_extra_src_ids: list[tuple[str, str]] = []
    for sf in test_extra_sources:
        rid = oid(f"ref:{sf}")
        name = Path(sf).name
        file_refs.append(f"\t\t{rid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; name = {q(name)}; path = {q(sf)}; sourceTree = \"<group>\"; }};")
        test_extra_src_ids.append((rid, name))

    # Synchronized root groups
    sync_specs = [
        ("core", "Frameworks/PreviewCore", ID["t_core"], ["Info.plist"]),
        ("archive", "Extensions/ArchiveFolderQuickLook", ID["t_archive"], ["Info.plist", "ArchiveFolderQuickLook.entitlements"]),
        ("markdown", "Extensions/MarkdownQuickLook", ID["t_markdown"], md_vendor_exceptions),
        ("code", "Extensions/CodeQuickLook", ID["t_code"], ["Info.plist", "CodeQuickLook.entitlements"]),
        ("data", "Extensions/DataQuickLook", ID["t_data"], ["Info.plist", "DataQuickLook.entitlements"]),
        ("app", "HostApp", ID["t_app"], host_exceptions),
        ("tests", "Tests/PreviewPlusTests", ID["t_tests"], []),
    ]
    sync_group_ids: dict[str, str] = {}
    for key, rel_path, target_id, ex_list in sync_specs:
        gid = oid(f"sync:{key}")
        sync_group_ids[key] = gid
        if ex_list:
            ex_id = oid(f"exc:{key}")
            ex_items = "\n".join(f"\t\t\t\t{q(item)}," for item in ex_list)
            sync_exceptions.append(
                f"\t\t{ex_id} /* Exceptions for {rel_path} */ = {{\n"
                f"\t\t\tisa = PBXFileSystemSynchronizedBuildFileExceptionSet;\n"
                f"\t\t\tmembershipExceptions = (\n{ex_items}\n\t\t\t);\n"
                f"\t\t\ttarget = {target_id};\n"
                f"\t\t}};"
            )
            sync_groups.append(
                f"\t\t{gid} /* {Path(rel_path).name} */ = {{\n"
                f"\t\t\tisa = PBXFileSystemSynchronizedRootGroup;\n"
                f"\t\t\texceptions = (\n\t\t\t\t{ex_id},\n\t\t\t);\n"
                f"\t\t\tpath = {q(rel_path)};\n"
                f"\t\t\tsourceTree = \"<group>\";\n"
                f"\t\t}};"
            )
        else:
            sync_groups.append(
                f"\t\t{gid} /* {Path(rel_path).name} */ = {{\n"
                f"\t\t\tisa = PBXFileSystemSynchronizedRootGroup;\n"
                f"\t\t\tpath = {q(rel_path)};\n"
                f"\t\t\tsourceTree = \"<group>\";\n"
                f"\t\t}};"
            )

    def add_dependency(from_key: str, to_target_id: str, to_name: str) -> str:
        proxy_id = oid(f"proxy:{from_key}->{to_name}")
        dep_id = oid(f"dep:{from_key}->{to_name}")
        container_proxies.append(
            f"\t\t{proxy_id} /* PBXContainerItemProxy */ = {{\n"
            f"\t\t\tisa = PBXContainerItemProxy;\n"
            f"\t\t\tcontainerPortal = {ID['project']} /* Project object */;\n"
            f"\t\t\tproxyType = 1;\n"
            f"\t\t\tremoteGlobalIDString = {to_target_id};\n"
            f"\t\t\tremoteInfo = {q(to_name)};\n"
            f"\t\t}};"
        )
        target_deps.append(
            f"\t\t{dep_id} /* PBXTargetDependency */ = {{\n"
            f"\t\t\tisa = PBXTargetDependency;\n"
            f"\t\t\ttarget = {to_target_id} /* {to_name} */;\n"
            f"\t\t\ttargetProxy = {proxy_id} /* PBXContainerItemProxy */;\n"
            f"\t\t}};"
        )
        return dep_id

    def format_settings(settings: dict[str, object]) -> str:
        lines = []
        for k in sorted(settings.keys()):
            v = settings[k]
            if isinstance(v, list):
                items = "\n".join(f"\t\t\t\t\t{q(str(x))}," for x in v)
                lines.append(f"\t\t\t\t{k} = (\n{items}\n\t\t\t\t);")
            else:
                lines.append(f"\t\t\t\t{k} = {q(str(v))};")
        return "\n".join(lines)

    def add_target_configs(key: str, target_name: str, debug_extra: dict[str, object], release_extra: dict[str, object]) -> str:
        list_id = oid(f"cfglist:{key}")
        dbg_id = oid(f"cfg:{key}:Debug")
        rel_id = oid(f"cfg:{key}:Release")
        for cfg_id, name, extra in [(dbg_id, "Debug", debug_extra), (rel_id, "Release", release_extra)]:
            build_configs.append(
                f"\t\t{cfg_id} /* {name} */ = {{\n"
                f"\t\t\tisa = XCBuildConfiguration;\n"
                f"\t\t\tbuildSettings = {{\n{format_settings(extra)}\n\t\t\t}};\n"
                f"\t\t\tname = {name};\n"
                f"\t\t}};"
            )
        cfg_lists.append(
            f"\t\t{list_id} /* Build configuration list for PBXNativeTarget \"{target_name}\" */ = {{\n"
            f"\t\t\tisa = XCConfigurationList;\n"
            f"\t\t\tbuildConfigurations = (\n\t\t\t\t{dbg_id} /* Debug */,\n\t\t\t\t{rel_id} /* Release */,\n\t\t\t);\n"
            f"\t\t\tdefaultConfigurationIsVisible = 0;\n"
            f"\t\t\tdefaultConfigurationName = Release;\n"
            f"\t\t}};"
        )
        return list_id

    # Project-level configurations
    proj_common = {
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "CLANG_ENABLE_MODULES": "YES",
        "CLANG_ENABLE_OBJC_ARC": "YES",
        "DEAD_CODE_STRIPPING": "YES",
        "DEVELOPMENT_TEAM": "2382TFX72P",
        "ENABLE_STRICT_OBJC_MSGSEND": "YES",
        "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
        "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES",
        "MACOSX_DEPLOYMENT_TARGET": "15.0",
        "SDKROOT": "macosx",
        "SWIFT_APPROACHABLE_CONCURRENCY": "YES",
        "SWIFT_DEFAULT_ACTOR_ISOLATION": "nonisolated",
        "SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY": "YES",
        "SWIFT_VERSION": "6.0",
    }
    proj_dbg = {
        **proj_common,
        "COPY_PHASE_STRIP": "NO",
        "DEBUG_INFORMATION_FORMAT": "dwarf",
        "ENABLE_TESTABILITY": "YES",
        "GCC_OPTIMIZATION_LEVEL": "0",
        "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"],
        "ONLY_ACTIVE_ARCH": "YES",
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG $(inherited)",
        "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
    }
    proj_rel = {
        **proj_common,
        "COPY_PHASE_STRIP": "YES",
        "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
        "DEPLOYMENT_POSTPROCESSING": "YES",
        "ENABLE_NS_ASSERTIONS": "NO",
        "GCC_OPTIMIZATION_LEVEL": "s",
        "SEPARATE_STRIP": "YES",
        "STRIP_INSTALLED_PRODUCT": "YES",
        "STRIP_STYLE": "non-global",
        "STRIP_SWIFT_SYMBOLS": "YES",
        "SWIFT_COMPILATION_MODE": "wholemodule",
        "SWIFT_OPTIMIZATION_LEVEL": "-Osize",
    }
    for cfg_id, name, settings in [(ID["proj_debug"], "Debug", proj_dbg), (ID["proj_release"], "Release", proj_rel)]:
        build_configs.append(
            f"\t\t{cfg_id} /* {name} */ = {{\n"
            f"\t\t\tisa = XCBuildConfiguration;\n"
            f"\t\t\tbaseConfigurationReference = {ID['version_xcconfig']} /* Version.xcconfig */;\n"
            f"\t\t\tbuildSettings = {{\n{format_settings(settings)}\n\t\t\t}};\n"
            f"\t\t\tname = {name};\n"
            f"\t\t}};"
        )
    cfg_lists.append(
        f"\t\t{ID['proj_cfg_list']} /* Build configuration list for PBXProject \"PreviewPlus\" */ = {{\n"
        f"\t\t\tisa = XCConfigurationList;\n"
        f"\t\t\tbuildConfigurations = (\n\t\t\t\t{ID['proj_debug']} /* Debug */,\n\t\t\t\t{ID['proj_release']} /* Release */,\n\t\t\t);\n"
        f"\t\t\tdefaultConfigurationIsVisible = 0;\n"
        f"\t\t\tdefaultConfigurationName = Release;\n"
        f"\t\t}};"
    )

    # 1. Target: PreviewCore (dynamic framework)
    core_src = oid("phase:core:src")
    core_fw = oid("phase:core:fw")
    core_res = oid("phase:core:res")
    build_phases.extend([
        f"\t\t{core_src} /* Sources */ = {{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};",
        f"\t\t{core_fw} /* Frameworks */ = {{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};",
        f"\t\t{core_res} /* Resources */ = {{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};",
    ])
    core_cfg = {
        "APPLICATION_EXTENSION_API_ONLY": "YES",
        "CODE_SIGN_STYLE": "Automatic",
        "DEFINES_MODULE": "YES",
        "DEVELOPMENT_TEAM": "2382TFX72P",
        "DYLIB_COMPATIBILITY_VERSION": "1",
        "DYLIB_CURRENT_VERSION": "1",
        "DYLIB_INSTALL_NAME_BASE": "@rpath",
        "GENERATE_INFOPLIST_FILE": "YES",
        "INFOPLIST_FILE": "Frameworks/PreviewCore/Info.plist",
        "INSTALL_PATH": "$(LOCAL_LIBRARY_DIR)/Frameworks",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/../Frameworks", "@loader_path/Frameworks"],
        "PRODUCT_BUNDLE_IDENTIFIER": "app.previewplus$(BUNDLE_ID_SUFFIX).core",
        "PRODUCT_NAME": "$(TARGET_NAME)",
        "SKIP_INSTALL": "YES",
    }
    core_cfg_list = add_target_configs("core", "PreviewCore", core_cfg, core_cfg)
    native_targets.append(
        f"\t\t{ID['t_core']} /* PreviewCore */ = {{\n"
        f"\t\t\tisa = PBXNativeTarget;\n"
        f"\t\t\tbuildConfigurationList = {core_cfg_list};\n"
        f"\t\t\tbuildPhases = (\n\t\t\t\t{core_src} /* Sources */,\n\t\t\t\t{core_fw} /* Frameworks */,\n\t\t\t\t{core_res} /* Resources */,\n\t\t\t);\n"
        f"\t\t\tbuildRules = ();\n"
        f"\t\t\tdependencies = ();\n"
        f"\t\t\tfileSystemSynchronizedGroups = (\n\t\t\t\t{sync_group_ids['core']},\n\t\t\t);\n"
        f"\t\t\tname = PreviewCore;\n"
        f"\t\t\tproductName = PreviewCore;\n"
        f"\t\t\tproductReference = {ID['p_core']} /* PreviewCore.framework */;\n"
        f"\t\t\tproductType = \"com.apple.product-type.framework\";\n"
        f"\t\t}};"
    )

    # Helper for the 4 Quick Look Extensions
    def make_extension_target(
        key: str,
        name: str,
        product_id: str,
        bundle_suffix: str,
        display_name: str,
        entitlements_path: str,
        info_plist_path: str,
        extra_frameworks: list[tuple[str, str, bool]] = (),
        extra_resources: list[tuple[str, str]] = (),
    ) -> None:
        target_id = ID[f"t_{key}"]
        src_p = oid(f"phase:{key}:src")
        fw_p = oid(f"phase:{key}:fw")
        res_p = oid(f"phase:{key}:res")

        fw_entries: list[str] = []
        bf_core = oid(f"bf:{key}:PreviewCore")
        add_build_file(bf_core, "PreviewCore.framework", file_ref=ID["p_core"])
        fw_entries.append(f"\t\t\t\t{bf_core} /* PreviewCore.framework in Frameworks */,")

        bf_quartz = oid(f"bf:{key}:Quartz")
        add_build_file(bf_quartz, "Quartz.framework", file_ref=ID["fw_quartz"])
        fw_entries.append(f"\t\t\t\t{bf_quartz} /* Quartz.framework in Frameworks */,")

        pkg_deps: list[str] = []
        for label, ref_id, is_pkg in extra_frameworks:
            bf = oid(f"bf:{key}:{label}")
            if is_pkg:
                add_build_file(bf, label, product_ref=ref_id)
                pkg_deps.append(f"\t\t\t\t{ref_id} /* {label} */,")
            else:
                add_build_file(bf, label, file_ref=ref_id)
            fw_entries.append(f"\t\t\t\t{bf} /* {label} in Frameworks */,")

        res_entries: list[str] = []
        for rid, rname in extra_resources:
            bf = oid(f"bf:{key}:res:{rid}")
            add_build_file(bf, rname, file_ref=rid)
            res_entries.append(f"\t\t\t\t{bf} /* {rname} in Resources */,")

        build_phases.append(f"\t\t{src_p} /* Sources */ = {{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};")
        build_phases.append(
            f"\t\t{fw_p} /* Frameworks */ = {{\n\t\t\tisa = PBXFrameworksBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tfiles = (\n" + "\n".join(fw_entries) + f"\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"
        )
        build_phases.append(
            f"\t\t{res_p} /* Resources */ = {{\n\t\t\tisa = PBXResourcesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tfiles = (\n" + "\n".join(res_entries) + f"\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"
        )

        dep_core = add_dependency(key, ID["t_core"], "PreviewCore")
        ext_cfg = {
            "APPLICATION_EXTENSION_API_ONLY": "YES",
            "CODE_SIGN_ENTITLEMENTS": entitlements_path,
            "CODE_SIGN_STYLE": "Automatic",
            "DEVELOPMENT_TEAM": "2382TFX72P",
            "ENABLE_APP_SANDBOX": "YES",
            "ENABLE_HARDENED_RUNTIME": "YES",
            "ENABLE_USER_SELECTED_FILES": "readonly",
            "GENERATE_INFOPLIST_FILE": "YES",
            "INFOPLIST_FILE": info_plist_path,
            "INFOPLIST_KEY_CFBundleDisplayName": display_name,
            "LD_RUNPATH_SEARCH_PATHS": [
                "$(inherited)",
                "@executable_path/../Frameworks",
                "@executable_path/../../../../Frameworks",
            ],
            "PRODUCT_BUNDLE_IDENTIFIER": f"app.previewplus$(BUNDLE_ID_SUFFIX).{bundle_suffix}",
            "PRODUCT_NAME": "$(TARGET_NAME)",
            "SKIP_INSTALL": "YES",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "QUICK_LOOK_EXTENSION $(inherited)",
        }
        cfg_list = add_target_configs(key, name, ext_cfg, ext_cfg)
        pkg_section = (
            f"\t\t\tpackageProductDependencies = (\n" + "\n".join(pkg_deps) + "\n\t\t\t);\n"
            if pkg_deps else ""
        )
        native_targets.append(
            f"\t\t{target_id} /* {name} */ = {{\n"
            f"\t\t\tisa = PBXNativeTarget;\n"
            f"\t\t\tbuildConfigurationList = {cfg_list};\n"
            f"\t\t\tbuildPhases = (\n\t\t\t\t{src_p} /* Sources */,\n\t\t\t\t{fw_p} /* Frameworks */,\n\t\t\t\t{res_p} /* Resources */,\n\t\t\t);\n"
            f"\t\t\tbuildRules = ();\n"
            f"\t\t\tdependencies = (\n\t\t\t\t{dep_core},\n\t\t\t);\n"
            f"\t\t\tfileSystemSynchronizedGroups = (\n\t\t\t\t{sync_group_ids[key]},\n\t\t\t);\n"
            f"\t\t\tname = {name};\n"
            f"{pkg_section}"
            f"\t\t\tproductName = {name};\n"
            f"\t\t\tproductReference = {product_id};\n"
            f"\t\t\tproductType = \"com.apple.product-type.app-extension\";\n"
            f"\t\t}};"
        )

    make_extension_target(
        key="archive",
        name="ArchiveFolderQuickLook",
        product_id=ID["p_archive"],
        bundle_suffix="archive",
        display_name="Preview Plus — Folders & Archives",
        entitlements_path="Extensions/ArchiveFolderQuickLook/ArchiveFolderQuickLook.entitlements",
        info_plist_path="Extensions/ArchiveFolderQuickLook/Info.plist",
    )
    make_extension_target(
        key="markdown",
        name="MarkdownQuickLook",
        product_id=ID["p_markdown"],
        bundle_suffix="markdown",
        display_name="Preview Plus — Markdown",
        entitlements_path="Extensions/MarkdownQuickLook/MarkdownQuickLook.entitlements",
        info_plist_path="Extensions/MarkdownQuickLook/Info.plist",
        extra_frameworks=[
            ("WebKit.framework", ID["fw_webkit"], False),
            ("Markdown", ID["pkg_prod_markdown_ext"], True),
        ],
        extra_resources=vendor_ref_ids,
    )
    make_extension_target(
        key="code",
        name="CodeQuickLook",
        product_id=ID["p_code"],
        bundle_suffix="code",
        display_name="Preview Plus — Source Code",
        entitlements_path="Extensions/CodeQuickLook/CodeQuickLook.entitlements",
        info_plist_path="Extensions/CodeQuickLook/Info.plist",
    )
    make_extension_target(
        key="data",
        name="DataQuickLook",
        product_id=ID["p_data"],
        bundle_suffix="data",
        display_name="Preview Plus — Data",
        entitlements_path="Extensions/DataQuickLook/DataQuickLook.entitlements",
        info_plist_path="Extensions/DataQuickLook/Info.plist",
    )

    # 6. Target: PreviewPlus (Host App)
    app_src = oid("phase:app:src")
    app_fw = oid("phase:app:fw")
    app_res = oid("phase:app:res")
    app_embed_fw = oid("phase:app:embed_fw")
    app_embed_ext = oid("phase:app:embed_ext")

    bf_app_core = oid("bf:app:PreviewCore")
    bf_app_quartz = oid("bf:app:Quartz")
    bf_app_samples = oid("bf:app:Samples")
    bf_embed_core = oid("bf:app:embed:PreviewCore")
    add_build_file(bf_app_core, "PreviewCore.framework", file_ref=ID["p_core"])
    add_build_file(bf_app_quartz, "Quartz.framework", file_ref=ID["fw_quartz"])
    add_build_file(bf_app_samples, "Samples", file_ref=ID["ref_samples"])
    add_build_file(bf_embed_core, "PreviewCore.framework", file_ref=ID["p_core"], attrs=["CodeSignOnCopy", "RemoveHeadersOnCopy"])

    embed_ext_entries: list[str] = []
    for key, fname in [
        ("archive", "ArchiveFolderQuickLook.appex"),
        ("markdown", "MarkdownQuickLook.appex"),
        ("code", "CodeQuickLook.appex"),
        ("data", "DataQuickLook.appex"),
    ]:
        bf = oid(f"bf:app:embed:{key}")
        add_build_file(bf, fname, file_ref=ID[f"p_{key}"], attrs=["RemoveHeadersOnCopy"])
        embed_ext_entries.append(f"\t\t\t\t{bf} /* {fname} in Embed Foundation Extensions */,")

    build_phases.extend([
        f"\t\t{app_src} /* Sources */ = {{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};",
        (
            f"\t\t{app_fw} /* Frameworks */ = {{\n\t\t\tisa = PBXFrameworksBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tfiles = (\n\t\t\t\t{bf_app_core},\n\t\t\t\t{bf_app_quartz},\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"
        ),
        (
            f"\t\t{app_res} /* Resources */ = {{\n\t\t\tisa = PBXResourcesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tfiles = (\n\t\t\t\t{bf_app_samples},\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"
        ),
        (
            f"\t\t{app_embed_fw} /* Embed Frameworks */ = {{\n\t\t\tisa = PBXCopyFilesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tdstPath = \"\";\n\t\t\tdstSubfolderSpec = 10;\n"
            f"\t\t\tfiles = (\n\t\t\t\t{bf_embed_core},\n\t\t\t);\n\t\t\tname = \"Embed Frameworks\";\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"
        ),
        (
            f"\t\t{app_embed_ext} /* Embed Foundation Extensions */ = {{\n\t\t\tisa = PBXCopyFilesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tdstPath = \"\";\n\t\t\tdstSubfolderSpec = 13;\n"
            f"\t\t\tfiles = (\n" + "\n".join(embed_ext_entries) + f"\n\t\t\t);\n\t\t\tname = \"Embed Foundation Extensions\";\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"
        ),
    ])

    app_deps = [
        add_dependency("app", ID["t_core"], "PreviewCore"),
        add_dependency("app", ID["t_archive"], "ArchiveFolderQuickLook"),
        add_dependency("app", ID["t_markdown"], "MarkdownQuickLook"),
        add_dependency("app", ID["t_code"], "CodeQuickLook"),
        add_dependency("app", ID["t_data"], "DataQuickLook"),
    ]
    app_cfg = {
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
        "CODE_SIGN_ENTITLEMENTS": "HostApp/PreviewPlus.entitlements",
        "CODE_SIGN_STYLE": "Automatic",
        "COMBINE_HIDPI_IMAGES": "YES",
        "DEVELOPMENT_TEAM": "2382TFX72P",
        "ENABLE_APP_SANDBOX": "YES",
        "ENABLE_HARDENED_RUNTIME": "YES",
        "ENABLE_USER_SELECTED_FILES": "readonly",
        "GENERATE_INFOPLIST_FILE": "YES",
        "INFOPLIST_FILE": "HostApp/Info.plist",
        "INFOPLIST_KEY_CFBundleDisplayName": "Preview Plus",
        "INFOPLIST_KEY_LSApplicationCategoryType": "public.app-category.utilities",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/../Frameworks"],
        "PRODUCT_BUNDLE_IDENTIFIER": "app.previewplus$(BUNDLE_ID_SUFFIX)",
        "PRODUCT_NAME": "Preview Plus",
        "REGISTER_APP_GROUPS": "YES",
    }
    app_cfg_list = add_target_configs("app", "PreviewPlus", app_cfg, app_cfg)
    native_targets.append(
        f"\t\t{ID['t_app']} /* PreviewPlus */ = {{\n"
        f"\t\t\tisa = PBXNativeTarget;\n"
        f"\t\t\tbuildConfigurationList = {app_cfg_list};\n"
        f"\t\t\tbuildPhases = (\n"
        f"\t\t\t\t{app_src} /* Sources */,\n"
        f"\t\t\t\t{app_fw} /* Frameworks */,\n"
        f"\t\t\t\t{app_res} /* Resources */,\n"
        f"\t\t\t\t{app_embed_fw} /* Embed Frameworks */,\n"
        f"\t\t\t\t{app_embed_ext} /* Embed Foundation Extensions */,\n"
        f"\t\t\t);\n"
        f"\t\t\tbuildRules = ();\n"
        f"\t\t\tdependencies = (\n" + "\n".join(f"\t\t\t\t{d}," for d in app_deps) + "\n\t\t\t);\n"
        f"\t\t\tfileSystemSynchronizedGroups = (\n\t\t\t\t{sync_group_ids['app']},\n\t\t\t);\n"
        f"\t\t\tname = PreviewPlus;\n"
        f"\t\t\tproductName = \"Preview Plus\";\n"
        f"\t\t\tproductReference = {ID['p_app']} /* Preview Plus.app */;\n"
        f"\t\t\tproductType = \"com.apple.product-type.application\";\n"
        f"\t\t}};"
    )

    # 7. Target: PreviewPlusTests (unit test bundle)
    test_src = oid("phase:tests:src")
    test_fw = oid("phase:tests:fw")
    test_res = oid("phase:tests:res")

    test_src_entries: list[str] = []
    for rid, name in test_extra_src_ids:
        bf = oid(f"bf:tests:src:{rid}")
        add_build_file(bf, name, file_ref=rid)
        test_src_entries.append(f"\t\t\t\t{bf} /* {name} in Sources */,")

    bf_test_core = oid("bf:tests:PreviewCore")
    bf_test_md = oid("bf:tests:Markdown")
    add_build_file(bf_test_core, "PreviewCore.framework", file_ref=ID["p_core"])
    add_build_file(bf_test_md, "Markdown", product_ref=ID["pkg_prod_markdown_test"])

    test_res_entries: list[str] = []
    for rid, name in vendor_ref_ids:
        bf = oid(f"bf:tests:res:{rid}")
        add_build_file(bf, name, file_ref=rid)
        test_res_entries.append(f"\t\t\t\t{bf} /* {name} in Resources */,")

    build_phases.extend([
        (
            f"\t\t{test_src} /* Sources */ = {{\n\t\t\tisa = PBXSourcesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tfiles = (\n" + "\n".join(test_src_entries) + f"\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"
        ),
        (
            f"\t\t{test_fw} /* Frameworks */ = {{\n\t\t\tisa = PBXFrameworksBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tfiles = (\n\t\t\t\t{bf_test_core},\n\t\t\t\t{bf_test_md},\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"
        ),
        (
            f"\t\t{test_res} /* Resources */ = {{\n\t\t\tisa = PBXResourcesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tfiles = (\n" + "\n".join(test_res_entries) + f"\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"
        ),
    ])

    test_deps = [
        add_dependency("tests", ID["t_app"], "PreviewPlus"),
        add_dependency("tests", ID["t_core"], "PreviewCore"),
    ]
    test_cfg = {
        "BUNDLE_LOADER": "$(TEST_HOST)",
        "CODE_SIGN_STYLE": "Automatic",
        "DEVELOPMENT_TEAM": "2382TFX72P",
        "GENERATE_INFOPLIST_FILE": "YES",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/../Frameworks", "@loader_path/../Frameworks"],
        "PRODUCT_BUNDLE_IDENTIFIER": "app.previewplus$(BUNDLE_ID_SUFFIX).tests",
        "PRODUCT_NAME": "$(TARGET_NAME)",
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "QUICK_LOOK_EXTENSION $(inherited)",
        "TEST_HOST": "$(BUILT_PRODUCTS_DIR)/Preview Plus.app/Contents/MacOS/Preview Plus",
    }
    test_cfg_list = add_target_configs("tests", "PreviewPlusTests", test_cfg, test_cfg)
    native_targets.append(
        f"\t\t{ID['t_tests']} /* PreviewPlusTests */ = {{\n"
        f"\t\t\tisa = PBXNativeTarget;\n"
        f"\t\t\tbuildConfigurationList = {test_cfg_list};\n"
        f"\t\t\tbuildPhases = (\n\t\t\t\t{test_src} /* Sources */,\n\t\t\t\t{test_fw} /* Frameworks */,\n\t\t\t\t{test_res} /* Resources */,\n\t\t\t);\n"
        f"\t\t\tbuildRules = ();\n"
        f"\t\t\tdependencies = (\n" + "\n".join(f"\t\t\t\t{d}," for d in test_deps) + "\n\t\t\t);\n"
        f"\t\t\tfileSystemSynchronizedGroups = (\n\t\t\t\t{sync_group_ids['tests']},\n\t\t\t);\n"
        f"\t\t\tname = PreviewPlusTests;\n"
        f"\t\t\tpackageProductDependencies = (\n\t\t\t\t{ID['pkg_prod_markdown_test']} /* Markdown */,\n\t\t\t);\n"
        f"\t\t\tproductName = PreviewPlusTests;\n"
        f"\t\t\tproductReference = {ID['p_tests']} /* PreviewPlusTests.xctest */;\n"
        f"\t\t\tproductType = \"com.apple.product-type.bundle.unit-test\";\n"
        f"\t\t}};"
    )

    # Groups
    main_group_children = [
        sync_group_ids["app"],
        sync_group_ids["core"],
        sync_group_ids["archive"],
        sync_group_ids["markdown"],
        sync_group_ids["code"],
        sync_group_ids["data"],
        sync_group_ids["tests"],
        ID["version_xcconfig"],
        ID["resources_group"],
        ID["frameworks_group"],
        ID["products_group"],
    ]
    resources_children = [ID["ref_samples"], *[rid for rid, _ in vendor_ref_ids], *[rid for rid, _ in test_extra_src_ids]]

    groups_section = "\n".join([
        f"\t\t{ID['main_group']} = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
        + "\n".join(f"\t\t\t\t{c}," for c in main_group_children)
        + "\n\t\t\t);\n\t\t\tsourceTree = \"<group>\";\n\t\t};",
        f"\t\t{ID['resources_group']} /* Bundled Resources */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
        + "\n".join(f"\t\t\t\t{c}," for c in resources_children)
        + "\n\t\t\t);\n\t\t\tname = \"Bundled Resources\";\n\t\t\tsourceTree = \"<group>\";\n\t\t};",
        f"\t\t{ID['frameworks_group']} /* Frameworks */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
        + f"\t\t\t\t{ID['fw_quartz']},\n\t\t\t\t{ID['fw_webkit']},\n"
        + "\n\t\t\t);\n\t\t\tname = Frameworks;\n\t\t\tsourceTree = \"<group>\";\n\t\t};",
        f"\t\t{ID['products_group']} /* Products */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
        + "\n".join(f"\t\t\t\t{ID[k]}," for k in ["p_app", "p_core", "p_archive", "p_markdown", "p_code", "p_data", "p_tests"])
        + "\n\t\t\t);\n\t\t\tname = Products;\n\t\t\tsourceTree = \"<group>\";\n\t\t};",
    ])

    pbxproj = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 77;
\tobjects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
{chr(10).join(container_proxies)}
/* End PBXContainerItemProxy section */

/* Begin PBXCopyFilesBuildPhase section */
{chr(10).join(bp for bp in build_phases if "PBXCopyFilesBuildPhase" in bp)}
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXFileReference section */
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFileSystemSynchronizedBuildFileExceptionSet section */
{chr(10).join(sync_exceptions)}
/* End PBXFileSystemSynchronizedBuildFileExceptionSet section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
{chr(10).join(sync_groups)}
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFrameworksBuildPhase section */
{chr(10).join(bp for bp in build_phases if "PBXFrameworksBuildPhase" in bp)}
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
{groups_section}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
{chr(10).join(native_targets)}
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{ID['project']} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1600;
\t\t\t\tLastUpgradeCheck = 1600;
\t\t\t}};
\t\t\tbuildConfigurationList = {ID['proj_cfg_list']};
\t\t\tcompatibilityVersion = "Xcode 15.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tko,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {ID['main_group']};
\t\t\tpackageReferences = (
\t\t\t\t{ID['pkg_swift_markdown']} /* XCRemoteSwiftPackageReference "swift-markdown" */,
\t\t\t);
\t\t\tpreferredProjectObjectVersion = 77;
\t\t\tproductRefGroup = {ID['products_group']} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{ID['t_app']} /* PreviewPlus */,
\t\t\t\t{ID['t_core']} /* PreviewCore */,
\t\t\t\t{ID['t_archive']} /* ArchiveFolderQuickLook */,
\t\t\t\t{ID['t_markdown']} /* MarkdownQuickLook */,
\t\t\t\t{ID['t_code']} /* CodeQuickLook */,
\t\t\t\t{ID['t_data']} /* DataQuickLook */,
\t\t\t\t{ID['t_tests']} /* PreviewPlusTests */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
{chr(10).join(bp for bp in build_phases if "PBXResourcesBuildPhase" in bp)}
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
{chr(10).join(bp for bp in build_phases if "PBXSourcesBuildPhase" in bp)}
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
{chr(10).join(target_deps)}
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
{chr(10).join(build_configs)}
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
{chr(10).join(cfg_lists)}
/* End XCConfigurationList section */

/* Begin XCRemoteSwiftPackageReference section */
\t\t{ID['pkg_swift_markdown']} /* XCRemoteSwiftPackageReference "swift-markdown" */ = {{
\t\t\tisa = XCRemoteSwiftPackageReference;
\t\t\trepositoryURL = "https://github.com/swiftlang/swift-markdown.git";
\t\t\trequirement = {{
\t\t\t\tkind = upToNextMajorVersion;
\t\t\t\tminimumVersion = 0.9.0;
\t\t\t}};
\t\t}};
/* End XCRemoteSwiftPackageReference section */

/* Begin XCSwiftPackageProductDependency section */
\t\t{ID['pkg_prod_markdown_ext']} /* Markdown */ = {{
\t\t\tisa = XCSwiftPackageProductDependency;
\t\t\tpackage = {ID['pkg_swift_markdown']} /* XCRemoteSwiftPackageReference "swift-markdown" */;
\t\t\tproductName = Markdown;
\t\t}};
\t\t{ID['pkg_prod_markdown_test']} /* Markdown */ = {{
\t\t\tisa = XCSwiftPackageProductDependency;
\t\t\tpackage = {ID['pkg_swift_markdown']} /* XCRemoteSwiftPackageReference "swift-markdown" */;
\t\t\tproductName = Markdown;
\t\t}};
/* End XCSwiftPackageProductDependency section */
\t}};
\trootObject = {ID['project']} /* Project object */;
}}
"""
    (PROJ_DIR / "project.pbxproj").write_text(pbxproj)

    xcworkspace = PROJ_DIR / "project.xcworkspace"
    xcworkspace.mkdir(parents=True, exist_ok=True)
    (xcworkspace / "contents.xcworkspacedata").write_text(
        """<?xml version="1.0" encoding="UTF-8"?>
<Workspace
   version = "1.0">
   <FileRef
      location = "self:">
   </FileRef>
</Workspace>
"""
    )

    scheme_xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES"
      buildArchitectures = "Automatic">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ID['t_app']}"
               BuildableName = "Preview Plus.app"
               BlueprintName = "PreviewPlus"
               ReferencedContainer = "container:PreviewPlus.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
      <Testables>
         <TestableReference
            skipped = "NO"
            parallelizable = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ID['t_tests']}"
               BuildableName = "PreviewPlusTests.xctest"
               BlueprintName = "PreviewPlusTests"
               ReferencedContainer = "container:PreviewPlus.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{ID['t_app']}"
            BuildableName = "Preview Plus.app"
            BlueprintName = "PreviewPlus"
            ReferencedContainer = "container:PreviewPlus.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{ID['t_app']}"
            BuildableName = "Preview Plus.app"
            BlueprintName = "PreviewPlus"
            ReferencedContainer = "container:PreviewPlus.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    (SCHEMES_DIR / "PreviewPlus.xcscheme").write_text(scheme_xml)
    print(f"Generated {PROJ_DIR} with 7 targets and shared scheme PreviewPlus.")


if __name__ == "__main__":
    main()
