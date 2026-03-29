# VoiceInput - macOS 语音输入法

按住右 Option 键说话，松开自动将文字注入当前输入框。

## 特性

- **按住即说** — 右 Option 键触发，零配置开箱即用
- **流式识别** — Apple Speech Recognition，实时显示转录文本
- **优雅 HUD** — 屏幕底部毛玻璃胶囊悬浮窗，实时音频波形动画
- **多语言** — 简体中文（默认）、繁体中文、英语、日语、韩语
- **LLM 纠错** — 可选接入 OpenAI 兼容 API，修复中英混杂识别错误（配森→Python）
- **输入法兼容** — 自动检测 CJK 输入法，临时切换 ASCII 确保粘贴正确
- **纯菜单栏** — LSUIElement 模式，无 Dock 图标

## 系统要求

- macOS 14.0+
- Apple Silicon / Intel

## 构建

```bash
make build    # 编译 + 签名
make run      # 编译 + 运行
make install  # 安装到 /Applications
make clean    # 清理
```

首次构建需要创建代码签名证书（避免每次编译重新授权辅助功能）：

```bash
# 生成自签名证书
openssl req -x509 -newkey rsa:2048 -keyout /tmp/vi_key.pem -out /tmp/vi_cert.pem \
    -days 3650 -nodes -subj "/CN=VoiceInput Dev" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=codeSigning"

# 导入到 keychain
security import /tmp/vi_key.pem -k ~/Library/Keychains/login.keychain-db -t priv -A
security import /tmp/vi_cert.pem -k ~/Library/Keychains/login.keychain-db -t cert -A
security add-trusted-cert -d -r trustRoot -k ~/Library/Keychains/login.keychain-db /tmp/vi_cert.pem
```

## 首次运行

需要授予三项权限：

1. **辅助功能** — 系统设置 → 隐私与安全 → 辅助功能 → 添加 VoiceInput
2. **麦克风** — 弹窗自动出现，点击允许
3. **语音识别** — 弹窗自动出现，点击允许

## 使用

1. 启动后菜单栏出现麦克风图标
2. 将光标放在任意输入框中
3. **按住右 Option 键**说话
4. **松开**，文字自动注入输入框

### LLM 纠错（可选）

菜单栏 → LLM Refinement → Settings，配置 OpenAI 兼容 API：
- API Base URL（如 `https://api.openai.com/v1`）
- API Key
- Model（如 `gpt-4o-mini`）

启用后，松开按键时会先经过 LLM 纠错再注入，特别适合中英文混杂场景。

## 技术栈

- Swift 6 / AppKit
- Apple Speech Recognition（SFSpeechRecognizer）
- AVAudioEngine（录音 + RMS 电平）
- CGEvent tap（全局快捷键）
- NSPanel + NSVisualEffectView（HUD 悬浮窗）
- Carbon TIS API（输入法检测与切换）

## 许可

MIT License
