鲸蓝贴贴  /  DeepSeek 娘头像与半身指针
Windows 10 / 11  ·  非官方同人设计

代码采用 GNU GPL v3.0（GPL-3.0-only）。美术资源保留权利，不适用 GPL。详细范围见仓库根目录的 LICENSE 与 ARTWORK.md。

先看效果

双击 Preview.html 即可离线试用，页面不会更改系统设置。将鼠标移到图案上方，可以切换背景、指针大小和动效。单击图案时，粉色圆点会短暂标出点击位置。页面尺寸按浏览器像素计算，实际显示还会受到系统缩放和浏览器缩放的影响。

Preview.png 是全套总览。五张头像和四张半身像组成 17 种指针。Motion.gif 里可以看到箭头边闪烁的星光、链接上方跳动的爱心、后台运行的气泡和绕着鲸鱼抱枕转动的月牙。HD 文件夹里是 17 张透明底指针大图。

安装与恢复

1. 先完整解压，再打开 DeepSeek-WhaleCloseup 文件夹。保留 Theme.ps1、SizePicker.cs、PointerEditor.cs 和素材文件夹。
2. 双击「01-安装动态版.cmd」或「02-安装静态版.cmd」，在弹出的窗口里选择大小。动态版含 4 个动态指针和 13 个静态指针。静态版将 17 项全部设为静态。
3. 首次从 Windows 默认的 32 像素安装时，窗口会预选 48 像素。点击预设按钮或在“自定义”框输入 32 至 128 之间的整数，查看四种常用指针。可以切换深浅色背景。点击“安装并应用”才会保存设置，按 Esc 或点“取消”不会更改系统。
4. 双击「04-调整指针大小.cmd」，点击“统一大小”可将 17 项调为同一大小，保留各自的样式。也可以点“单项调整…”分开设置。
5. 双击「03-恢复原指针.cmd」恢复之前的指针方案和大小。首次安装时的备份会保留到恢复时，切换版本和反复调整大小都不会覆盖它。只使用过 04 时，恢复脚本仅恢复大小。

安装仅影响当前 Windows 账户。此套与全身版「鲸蓝茶会」采用不同的方案名、安装目录和备份。若两套都已安装，可在“鼠标属性 → 指针”中切换。系统指针大小是账户的通用设置，脚本会同步更新辅助功能中的大小档位，鼠标速度保持不变。程序将指针文件复制到 %LOCALAPPDATA%\DeepSeek-WhaleCloseup，原指针和大小分别备份到 before.xml 和 before-size.xml。还原后备份按日期归档，本地指针副本保留。可在“鼠标属性 → 指针”中切换 DeepSeek - Whale Closeup (Motion) 或 DeepSeek - Whale Closeup (Static)。

单项调整

双击「05-单项调整.cmd」即可从当前方案开始，无需重装。在左侧选中一个用途，右侧可并排预览当前效果和调整后的效果。

只改大小时保留“保持当前样式”。只改样式时保留原来的大小。单项支持 16 至 128 像素，可以使用预设或输入整数。
将两个主题文件夹放在同一目录，或先安装另一套，即可在样式列表中混搭。也可以选 Windows 默认样式，或从本地导入 .cur、.ani 文件。
例如把“正常选择”设为鲸蓝贴贴动态 48 像素，“链接选择”设为鲸蓝茶会静态 40 像素，“文本选择”只缩小到 24 像素。其他指针保持原来的样式和大小。
蓝点表示本次待应用的修改。“撤销此项修改”只撤销当前行。点击“应用修改”后，当前组合会保存为本主题的 (Custom) 方案。取消会放弃本次所有修改。

Windows 共用一个基础尺寸。脚本按最大选中尺寸设置画布，最低 32 像素，为小指针补透明边并保留点击位置。系统缩放或手动修改全局大小仍会影响整套显示。
自定义指针副本存放在 %LOCALAPPDATA%\DeepSeek-WhaleCursors\Items，使用时请保留缓存。若第三方文件无法缩放，可根据提示为该项选择其他文件。

命令行也可以直接指定大小和样式。在解压后的目录打开 Windows PowerShell，运行下列命令之一。

.\Theme.ps1 -Action Motion -Size 48
.\Theme.ps1 -Action Static -Size 48
.\Theme.ps1 -Action Resize -Size 56
.\Theme.ps1 -Action Edit -Role Arrow -Style Motion -Size 48
.\Theme.ps1 -Action Edit -Role IBeam -Size 24
.\Theme.ps1 -Action Edit -Role Hand -Style Static
.\Theme.ps1 -Action Edit -Role Wait -CursorFile .\Motion\Wait.ani -Size 40
.\Theme.ps1 -Action Restore

若电脑限制脚本运行，也可以手动使用。按 Win + R，输入 main.cpl，打开“指针”选项卡。先将原方案另存，再双击想要更换的项目，浏览到 Cursors 中的 .cur 文件或 Motion 中的 .ani 文件，最后另存为新方案。手动设置时请将指针文件夹保存在固定位置。

尺寸

常用预设有 32、40、48、56、64、80、96 和 128 像素。预览按所选像素绘制，桌面大小还会受到系统缩放的影响。没有内置对应档位时，Windows 会缩放相近的资源。文本选择和精确选择的人物位于定位点右上方，点击位置分别在工字形竖线中点和十字准星中心。四向移动的点击位置在笑脸中心。

静态文件每个内置 32、40、48、56、64、80、96、128 像素。
动态文件每帧内置 32、40、48、56、64、96 像素。

指针对照

正常选择    Arrow         可选动态
帮助选择    Help
后台运行    AppStarting   可选动态
忙碌        Wait          可选动态
精确选择    Crosshair
文本选择    IBeam
手写        NWPen
不可用      No
垂直调整    SizeNS
水平调整    SizeWE
对角调整 ↘  SizeNWSE
对角调整 ↗  SizeNESW
移动        SizeAll
候选选择    UpArrow
链接选择    Hand          可选动态
位置选择    Pin
个人选择    Person

创作参考

角色按提供的三张参考图和上一套的画风重新绘制。保留弯呆毛、白色蕾丝发箍、鳍耳、蓝色蝴蝶结和宝石领结。指针沿用上一套的基本形状，重新安排了近景表情和手势，加入爱心与月牙。

鲸鱼娘社区设定与形象来源
https://github.com/Neko3000/deepseek-whalechan/blob/main/README.zh.md

Q 版功能指针的图形和点击位置参考
https://github.com/kaomei/mouse-pointer-theme-maker

Windows 多尺寸指针封装参考
https://github.com/WoodPig4869/material-dark-cursors
