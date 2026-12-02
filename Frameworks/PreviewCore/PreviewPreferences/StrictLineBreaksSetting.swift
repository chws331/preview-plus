//
//  StrictLineBreaksSetting.swift
//  PreviewCore
//

import Foundation

public enum StrictLineBreaksSetting {
    public static let defaultsKey = "PreviewPlus.strictLineBreaks"

    public static var current: Bool {
        get { read(from: PreviewPreferencesStore.storageDefaults()) }
        set { write(newValue, to: PreviewPreferencesStore.storageDefaults()) }
    }

    public static func read(from defaults: UserDefaults?) -> Bool {
        defaults?.bool(forKey: defaultsKey) ?? false
    }

    public static func write(_ enabled: Bool, to defaults: UserDefaults?) {
        if enabled {
            defaults?.set(true, forKey: defaultsKey)
        } else {
            defaults?.removeObject(forKey: defaultsKey)
        }
    }
}
