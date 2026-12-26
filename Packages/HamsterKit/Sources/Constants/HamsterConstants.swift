//
//  HamsterConstants.swift
//
//
//  Created by morse on 2023/7/3.
//

import Foundation

/// Hamster 应用常量
public enum HamsterConstants {
  /// AppGroup ID（自行签名的版本：由构建参数 HAMSTER_APP_ID 决定，写在应用与键盘的 Info.plist 中）
  public static let appGroupName = Bundle.main.object(forInfoDictionaryKey: "HamsterAppGroup") as? String ?? "group.dev.fuxiao.app.Hamster"

  /// iCloud ID
  public static let iCloudID = "iCloud.dev.fuxiao.app.hamsterapp"

  /// keyboard Bundle ID
  public static let keyboardBundleID = "dev.fuxiao.app.Hamster.HamsterKeyboard"

  /// 跳转至系统添加键盘URL
  public static let addKeyboardPath = "app-settings:root=General&path=Keyboard/KEYBOARDS"

  // MARK: RIME 数据目录常量

  /// RIME 预先构建的数据目录中
  public static let rimeSharedSupportPathName = "SharedSupport"

  /// RIME UserData目录
  public static let rimeUserPathName = "Rime"

  /// RIME 内置输入方案及配置zip包
  public static let inputSchemaZipFile = "SharedSupport.zip"

  /// 默认内置输入方案目录/包名（book-translator 的 rime/dist/hamster.zip）
  public static let defaultRimeSchemaName = "rime-package"

  /// 默认内置输入方案 schema_id
  public static let defaultRimeSchemaId = "mixed"

  /// 仓内置用户方案 zip 包文件名
  public static let userDataZipFile = "\(defaultRimeSchemaName).zip"

  /// APP URL
  /// 注意: 此值需要与info.plist中的参数保持一致
  public static let appURL = "hamster2line://app"
}
