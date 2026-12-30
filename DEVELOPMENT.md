# 构建与验证

直接使用指针只需下载并解压[发行包](https://github.com/YanQuan-dozzy/deepseek-whale-cursors/releases)。开发命令均在仓库根目录执行。

## 选择配置

[themes.json](themes.json) 以成品目录名为键，记录主题名称、构建配置和所属合集。两辑 AI 娘的动画时序相同，因此共用一组头像与全身配置。鲸鱼娘沿用原有时序和点击位置。

| 配置名 | 使用对象 | 配置文件 |
| --- | --- | --- |
| `maid` | 鲸蓝茶会 | [maid.json](profiles/maid.json) |
| `closeup` | 鲸蓝贴贴 | [closeup.json](profiles/closeup.json) |
| `ai-full` | 两辑 AI 娘全身版 | [ai-full.json](profiles/ai-full.json) |
| `ai-closeup` | 两辑 AI 娘头像版 | [ai-closeup.json](profiles/ai-closeup.json) |

每条记录的 `id` 是 Windows 指针用途，`x` 和 `y` 是 64 × 64 坐标系中的点击位置。`rates` 以 1/60 秒为单位记录每帧持续时间，`[0]` 表示静态。

## 用自己的 PNG 帧生成 CUR 和 ANI

准备 Node.js 22.12 或更高版本，在仓库根目录运行 `npm ci`。仓库提供合成后的指针成品和预览，原画和独立表情图集未公开。

在 `input/` 放入带透明通道的正方形 PNG，按 `用途_帧序号.png` 命名。静态项如 `IBeam_0.png`。正常选择动画使用 `Arrow_0.png` 到 `Arrow_11.png`，其余各项的帧数见对应配置的 `rates`。第一帧也用于静态版。每个配置共需 77 张图。

```powershell
npm run build -- ai-closeup input
python tools/verify.py dist/ai-closeup
```

将 `ai-closeup` 换成表内其他配置名即可使用不同的点击位置与动画时序。编译器只写入 `dist/<配置名>/Cursors` 和 `dist/<配置名>/Motion`。同名构建会更新该目录，不会改动桌面设置。

静态 CUR 含 32、40、48、56、64、80、96 和 128 px。动态 ANI 的每帧含 32、40、48、56、64 和 96 px。其他尺寸由 Windows 选择相近资源缩放。

## 测试

运行 `npm test` 检查位图编码、点击位置、动画时序、12 个离线页的数据以及两辑合集链接。以下命令另需 Windows、Python 3 和 Windows PowerShell 5.1。

```powershell
python tools/verify.py MiniMax-StudioFull
powershell.exe -NoProfile -STA -File tools/test-setup.ps1 -Theme MiniMax-StudioFull
```

`verify.py` 通过 Windows 接口加载每个内置尺寸，检查颜色深度、点击位置、帧数和时序，并核对动画首帧与静态资源。安装测试用内存对象代替注册表和系统刷新，覆盖尺寸选择、取消、单项调整、混搭、导入、旧备份、失败回滚和恢复。

```powershell
$themes = (Get-Content -Encoding UTF8 -Raw themes.json | ConvertFrom-Json).PSObject.Properties.Name
foreach ($theme in $themes) {
    powershell.exe -NoProfile -STA -File tools/test-setup.ps1 -Theme $theme
    if ($LASTEXITCODE) { throw $theme }
}
```

## 打包仓库中的成品

```powershell
python tools/pack.py --theme Qwen-SilkCloseup
python tools/pack.py --all
```

第一条生成单套 ZIP。第二条从清单读取全部主题，生成 12 个单套 ZIP、两个合集和 `dist/SHA256SUMS.txt`。打包时检查文件清单、重新解压并逐字节比对。单套还会运行原生加载和安装脚本的 `Check` 检查。默认运行 `python tools/pack.py` 仍打包鲸蓝茶会，`--closeup` 仍打包鲸蓝贴贴。

## 在命令行调整已安装的指针

以下命令会实际应用到当前 Windows 用户。进入目标主题目录后按需执行。

```powershell
# 正常选择换为 48 px 的动态版
.\Theme.ps1 -Action Edit -Role Arrow -Style Motion -Size 48
# 仅调整文本选择的大小
.\Theme.ps1 -Action Edit -Role IBeam -Size 24
# 链接选择改为静态版
.\Theme.ps1 -Action Edit -Role Hand -Style Static
# 指定一个本地动画文件和尺寸
.\Theme.ps1 -Action Edit -Role Wait -CursorFile .\Motion\Wait.ani -Size 40
```
