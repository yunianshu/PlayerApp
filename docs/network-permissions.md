# 联网权限回归

Android 主清单和 HarmonyOS entry 模块都显式声明 INTERNET，供模型列表、AI 请求和在线地图使用。不要仅依赖 Android debug/profile 清单或第三方插件合并带入权限。

## 源码检查

在仓库根目录执行：

```sh
python -m unittest discover -s app/tool/tests -p test_network_permissions.py -v
```

这些测试已包含在 CI 的 `native-policy-tests` 中，仅检查源码声明，不代表已验证 release 合并清单、安装包或真机联网。

## 发布包检查

在已配置相应 SDK 与签名的环境完成以下步骤：

1. 在 `app/` 执行 `flutter build apk --release`。检查 `build/app/intermediates/` 下本次构建的 release 合并清单（目录随 Android Gradle Plugin 版本变化），确认存在 `android.permission.INTERNET`，没有 `maxSdkVersion` 限制或移除规则。
2. 对本次生成的 APK 执行 Android SDK 命令 `apkanalyzer manifest permissions build/app/outputs/flutter-apk/app-release.apk`，确认包含 `android.permission.INTERNET`。不要用 debug APK 代替 release 验证。
3. 按 [鸿蒙指南](harmonyos.md) 配置工具链，在 `app/` 执行 `python tool/ohos_build.py release --analyze`。检查本次生成的 HAP 中 `module.json` 的 `module.requestPermissions`，确认包含 `ohos.permission.INTERNET`。可用 ZIP 工具只读解包查看，不能只检查源码中的 `module.json5`。
4. 分别安装 release APK/HAP，使用用户配置的有效服务地址和凭据获取模型，并验证断网后的错误反馈及恢复联网后的重试。凭据不能写进测试、日志或提交记录。

缺少工具链、签名、产物或设备时，明确记录尚未验证的步骤，不以源码测试通过代替发布包和真机验证。
