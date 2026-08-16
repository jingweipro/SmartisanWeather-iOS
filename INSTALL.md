# 安装与自签

Release 中的 IPA 是未签名包，不能直接安装。请使用自己的自签工具，并确保主 App 与 `PlugIns/SmartisanWeatherWidget.appex` 一起签名。

```text
主 App: com.jingweipro.SmartisanWeatheriOS
Widget: com.jingweipro.SmartisanWeatheriOS.Widget
```

也可以直接在 Xcode 中打开工程，选择自己的 Team 后连接 iPhone 运行。设备需要开启开发者模式并保持解锁信任状态。
