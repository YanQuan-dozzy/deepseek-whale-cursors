# DeepSeek 鲸鱼娘鼠标指针

两套非官方 Windows 10 / 11 鼠标主题，每套都有 17 种指针状态。动态版的正常选择、链接选择、后台运行和忙碌带有动画，其余状态保持静止。也可以安装全静态版。

**[下载完整仓库 ZIP](https://github.com/YanQuan-dozzy/deepseek-whale-cursors/archive/refs/heads/main.zip)**　·　[代码许可](LICENSE)　·　[美术资源声明](ARTWORK.md)

> **代码采用 GNU GPL v3.0（GPL-3.0-only）。成品中的美术资源和预览图保留权利，不适用 GPL。**

## 鲸蓝贴贴 · 头像与半身版

以脸部表情和手势为主。指向链接时眨眼比心，忙碌时趴在鲸鱼抱枕上打盹。建议先试 48 px。

![鲸蓝贴贴的正常选择、链接选择、后台运行和忙碌动画](DeepSeek-WhaleCloseup/Motion.gif)

[查看 17 种状态](DeepSeek-WhaleCloseup/Preview.png)　·　[主题文件](DeepSeek-WhaleCloseup)　·　[使用说明](DeepSeek-WhaleCloseup/README.txt)

## 鲸蓝茶会 · 全身版

保留长卷发、鲸尾和蓝白女仆裙。普通箭头旁是挥手的小鲸娘，忙碌时会抱着枕头睡觉。喜欢服装细节可以试试 64 px。

![鲸蓝茶会的正常选择、链接选择、后台运行和忙碌动画](DeepSeek-WhaleMaid/Motion.gif)

[查看 17 种状态](DeepSeek-WhaleMaid/Preview.png)　·　[主题文件](DeepSeek-WhaleMaid)　·　[使用说明](DeepSeek-WhaleMaid/README.txt)

## 安装与试用

下载并完整解压，打开想用的主题目录。无需安装 Node.js 或 Python。双击 `Preview.html` 可在浏览器离线试用。把鼠标移到图案上查看指针，单击可查看点击位置。试用页不会修改系统设置。

| 文件 | 用途 |
| --- | --- |
| `01-安装动态版.cmd` | 预览动态指针，选好大小后安装 |
| `02-安装静态版.cmd` | 安装 17 个静态指针 |
| `03-恢复原指针.cmd` | 恢复首次安装或调整前备份的指针方案和大小 |
| `04-调整指针大小.cmd` | 统一当前 17 项的大小，保留各自的样式。也可转到单项调整 |
| `05-单项调整.cmd` | 分别设置每一项的样式和大小，可同时修改多项 |

安装窗口提供 8 个尺寸预设和深浅背景预览，也可输入 32 至 128 之间的整数。首次从系统默认的 32 px 安装时预选 48 px。屏幕缩放会影响实际显示大小。

脚本使用 Windows PowerShell 和系统自带的 .NET，在当前用户的 `%LOCALAPPDATA%` 下分开保存两套主题及其备份。两套可以共存，在“鼠标属性 → 指针”里切换。大小属于当前账户的通用设置。若依次安装两套并想回到最早的状态，请按相反顺序恢复。

如果系统策略限制脚本运行，可以按 Win + R，输入 `main.cpl`，在“指针”选项卡中先另存当前方案，再逐项选择 `Cursors` 里的静态文件和 `Motion` 里的动画文件。手动安装后请保留所选文件的位置。

## 单独调整样式和大小

双击 **`05-单项调整.cmd`**，直接从当前方案开始，无需重装。下面的例子把正常选择换成 48 px 的动态头像，链接换成 40 px 的静态全身像，只把文本指针缩小到 24 px。其余 14 项保留原来的样式和大小。

![单项调整窗口，可对比当前指针和调整后的指针](PointerEditor.png)

1. 在左侧选择用途。只改大小时，保留“保持当前样式”。只换样式时，保留当前大小。自定义大小可填 16 至 128 的整数。
2. 两个主题文件夹放在同一目录，或另一套已经安装时，就可以从下拉框混搭。也可选择 Windows 默认样式，或通过“从文件选择”导入本地 `.cur`、`.ani`。
3. 可以切换深浅背景比较效果。蓝点标出待应用的项目。“撤销此项修改”只撤销当前行的待应用修改。点击“应用修改”保存为当前主题的 `(Custom)` 方案，取消则放弃本次修改。

Windows 共用一个基础尺寸。脚本以最大选中尺寸为准，最低 32 px，给较小的指针补透明边并保留点击位置。缓存保存在 `%LOCALAPPDATA%\DeepSeek-WhaleCursors\Items`，原文件保持不变。使用自定义方案期间请保留缓存。系统缩放和 Windows 的全局大小滑块会影响整套显示，后续微调请继续使用 `05`。旧式第三方指针若无法缩放，窗口会提示需要替换的项目。

也可在主题目录用 Windows PowerShell 直接应用。用途名称见窗口右侧标题和各主题的 `README.txt`。

```powershell
# 当前主题的动态箭头，48 px
.\Theme.ps1 -Action Edit -Role Arrow -Style Motion -Size 48
# 仅调整文本指针大小
.\Theme.ps1 -Action Edit -Role IBeam -Size 24
# 仅把链接换成静态版
.\Theme.ps1 -Action Edit -Role Hand -Style Static
# 从文件导入，并单独指定大小
.\Theme.ps1 -Action Edit -Role Wait -CursorFile .\Motion\Wait.ani -Size 40
```

## 用自己的素材构建

成品可以直接使用。构建工具接受自行准备的透明正方形 PNG 帧。仓库不含角色原画、独立表情图集或制作原画的工程文件。

1. 安装 Node.js 22.12 或更高版本，在仓库根目录运行 `npm ci`。
2. 选择 [全身版配置](profiles/maid.json) 或 [近景版配置](profiles/closeup.json)。`id` 是 Windows 指针用途，`x` 和 `y` 是 64 × 64 坐标系中的点击位置。`rates` 描述每帧持续的时间，单位为 1/60 秒。`[0]` 表示单张静态图。
3. 将素材放进本地 `input/` 目录，按 `用途_帧序号.png` 命名，序号从 0 开始。静态角色如 `IBeam_0.png`，动画角色如 `Arrow_0.png` 到 `Arrow_11.png`。每个用途的总帧数与配置里的 `rates` 长度相同。
4. 根据所选配置运行以下命令之一。结果写入 `dist/`，不会覆盖仓库内的主题或当前系统指针。

```powershell
npm run build -- maid input
npm run build -- closeup input
```

静态 CUR 包含 32、40、48、56、64、80、96 和 128 px。动态 ANI 每帧包含 32、40、48、56、64 和 96 px。Windows 会为其他尺寸选择相近的图像进行缩放。

## 测试与打包

`npm test` 检查指针编码、动画时序和预览数据。以下命令在 Windows 上运行，需要 Python 3 和 Windows PowerShell。验证工具会调用 Windows 加载光标，安装测试使用内存模拟设置，不会应用主题。

```powershell
python tools/verify.py DeepSeek-WhaleMaid
python tools/verify.py DeepSeek-WhaleCloseup
powershell.exe -NoProfile -STA -File tools/test-setup.ps1
powershell.exe -NoProfile -STA -File tools/test-setup.ps1 -Closeup
python tools/pack.py
python tools/pack.py --closeup
```

最后两条命令将仓库中现有的两套成品分别打包到本地 `dist/`，并随包附上许可文件。

## 许可和致谢

软件代码依 [GNU General Public License v3.0](LICENSE) 发布，仅适用第 3 版。成品指针中的图像、动画、美术预览及网页内嵌图形适用[美术资源声明](ARTWORK.md)。本仓库不代表 DeepSeek 官方。

创作参考包括 [鲸鱼娘社区设定](https://github.com/Neko3000/deepseek-whalechan)、[Q 版指针设计案例](https://github.com/kaomei/mouse-pointer-theme-maker) 与 [Windows 多尺寸光标项目](https://github.com/WoodPig4869/material-dark-cursors)。
