// SPDX-License-Identifier: GPL-3.0-only
// The picker only previews files. Theme.ps1 applies the selected size after OK.
using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace WhaleMaid {
  sealed class CursorSample : IDisposable {
    [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern IntPtr LoadImageW(IntPtr instance,string file,uint type,int w,int h,uint flags);
    [DllImport("user32.dll")] static extern bool DestroyCursor(IntPtr cursor);
    [DllImport("user32.dll")] static extern bool DrawIconEx(IntPtr dc,int x,int y,IntPtr icon,int w,int h,uint frame,IntPtr brush,uint flags);
    readonly string filename;
    readonly int[] ends;
    readonly int length;
    IntPtr handle;
    public CursorSample(string folder,string name,bool motion) {
      filename = Path.Combine(folder,motion ? "Motion" : "Cursors",name+(motion ? ".ani" : ".cur"));
      if(!motion) return;
      // In this theme the ACON header is followed by a rate chunk in 1/60 s units.
      using(var f = new BinaryReader(File.OpenRead(filename))) {
        f.BaseStream.Position=56;
        if(f.ReadUInt32()!=0x65746172) return;
        int count=f.ReadInt32()/4;
        if(count<1 || count>256) return;
        ends=new int[count];
        for(int i=0;i<count;i++) ends[i] = (length += Math.Max(1,f.ReadInt32()));
      }
    }
    public void ResizeTo(int size) {
      IntPtr h = LoadImageW(IntPtr.Zero,filename,2,size,size,0x10);
      if(h==IntPtr.Zero) throw new IOException("无法加载指针 " + filename);
      Dispose();
      handle = h;
    }
    public void Draw(IntPtr dc, int x,int y,int size,long ms) {
      uint frame=0;
      if(ends!=null) {
        int t=(int)(ms*60/1000 % length);
        while(frame+1<ends.Length && t>=ends[frame]) frame++;
      }
      if(!DrawIconEx(dc,x,y,handle,size,size,frame,IntPtr.Zero,3))
        DrawIconEx(dc,x,y,handle,size,size,0,IntPtr.Zero,3);
    }
    public void Dispose() { if(handle!=IntPtr.Zero) DestroyCursor(handle); handle=IntPtr.Zero; }
  }

  sealed class SamplePanel : Panel {
    readonly CursorSample[] samples;
    readonly Stopwatch clock=Stopwatch.StartNew();
    readonly Timer timer = new Timer();
    readonly string[] names = {"正常选择","链接选择","后台运行","忙碌"};
    int pixels;
    public bool Dark;
    public SamplePanel(string root,bool motion) {
      DoubleBuffered=true;
      samples=Array.ConvertAll(new[]{"Arrow","Hand","AppStarting","Wait"},s=>new CursorSample(root,s,motion));
      timer.Interval=33;
      timer.Tick+=delegate { Invalidate(); };
      if(motion) timer.Start();
    }
    public void SetPixels(int n) {
      if(n==pixels) return;
      foreach(var item in samples) item.ResizeTo(n);
      pixels=n;
      Invalidate();
    }
    protected override void OnPaint(PaintEventArgs e) {
      var g=e.Graphics;
      g.Clear(Dark ? Color.FromArgb(23,40,75) : Color.FromArgb(244,243,255));
      if(pixels<1) return;
      int col=Width/4;
      Color c=Dark ? Color.FromArgb(216,234,255) : Color.FromArgb(53,79,119);
      for(int i=0;i<4;i++) {
        TextRenderer.DrawText(g,names[i],Font,new Rectangle(i*col,Height-34,col,23),c,
            TextFormatFlags.HorizontalCenter|TextFormatFlags.VerticalCenter);
      }
      IntPtr dc=g.GetHdc();
      try {
        for(int i=0;i<4;i++) samples[i].Draw(dc,i*col+(col-pixels)/2,(Height-32-pixels)/2,pixels,clock.ElapsedMilliseconds);
      } finally {g.ReleaseHdc(dc);}
    }
    protected override void Dispose(bool disposing) {
      if(disposing) {timer.Dispose(); foreach(var s in samples) s.Dispose();}
      base.Dispose(disposing);
    }
  }

  public sealed class SizePicker : Form {
    readonly Color ink=Color.FromArgb(23,46,89), blue=Color.FromArgb(173,55,83), muted=Color.FromArgb(79,102,141);
    readonly SamplePanel preview;
    readonly NumericUpDown field;
    readonly Button[] options;
    readonly Button background,confirm;
    readonly int[] presets={32,40,48,56,64,80,96,128};
    readonly PictureBox logo;
    readonly Font body,heading,bold;
    public int Pixels {get { return (int)field.Value; }}
    public SizePicker(string root, string mode, bool motion, int current, bool activeTheme) {
      Text="MiniMax 娘 · 头像版  ·  指针大小";
      StartPosition=FormStartPosition.CenterScreen;
      AutoScaleMode=AutoScaleMode.None;
      FormBorderStyle=FormBorderStyle.FixedDialog;
      MaximizeBox=false; MinimizeBox=false; ShowIcon=false;
      BackColor=Color.White; ClientSize=new Size(660,492);
      body=new Font("Microsoft YaHei UI",14,FontStyle.Regular,GraphicsUnit.Pixel);
      heading=new Font("Microsoft YaHei UI",22,FontStyle.Bold,GraphicsUnit.Pixel);
      bold=new Font("Microsoft YaHei UI",15,FontStyle.Bold,GraphicsUnit.Pixel);
      Font=body;
      logo=new PictureBox{Bounds=new Rectangle(21,14,64,64),SizeMode=PictureBoxSizeMode.Zoom};
      using(var img=Image.FromFile(Path.Combine(root,"HD","Arrow.png"))) {
        var icon=new Bitmap(64,64);
        using(var g=Graphics.FromImage(icon)) {
          g.InterpolationMode=System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
          g.PixelOffsetMode=System.Drawing.Drawing2D.PixelOffsetMode.HighQuality;
          g.DrawImage(img,new Rectangle(0,0,64,64));
        }
        logo.Image=icon;
      }
      Controls.Add(logo);
      bool systemOnly=mode=="Resize" && !activeTheme;
      LabelAt(systemOnly ? "系统指针大小" : "MiniMax 娘 · 头像版  ·  "+(motion?"动态版":"静态版"),94,14,390,35,heading,ink);
      LabelAt("当前系统大小  "+current+" px",95,49,380,25,body,muted);
      background=MakeButton("深色预览",524,28,112,35);
      preview=new SamplePanel(root,motion){Bounds=new Rectangle(24,90,612,176),Font=body};
      Controls.Add(preview);
      background.Click+=delegate {
        preview.Dark=!preview.Dark;
        background.Text=preview.Dark ? "浅色预览":"深色预览";
        preview.Invalidate();
      };
      LabelAt("指针大小",23,282,108,33,bold,ink);
      LabelAt("自定义",441,281,65,34,body,muted);
      int initial=(!activeTheme && current==32) ? 48 : current;
      field=new NumericUpDown{Minimum=32,Maximum=128,Value=(initial>=32 && initial<=128 ? initial : 48),
          Bounds=new Rectangle(506,285,93,31),TextAlign=HorizontalAlignment.Center,Font=bold,ForeColor=ink,
          AccessibleName="自定义指针大小，32 到 128 像素"};
      Controls.Add(field);
      LabelAt("px",608,282,30,32,body,muted);
      options=new Button[presets.Length];
      for(int i=0;i<presets.Length;i++){
        int value=presets[i];
        Button button=MakeButton(value.ToString(),24+i*77,325,72,42);
        options[i]=button;
        button.Click+=delegate {field.Value=value;};
      }
      field.ValueChanged+=delegate {UpdatePreview();};
      LabelAt(systemOnly ? "这里用MiniMax 娘 · 头像版演示大小。应用时保留现有样式。" : "预览按所选像素绘制。应用后，Windows 会按屏幕缩放显示。",23,376,612,29,body,muted);
      var foot=new Panel{Bounds=new Rectangle(0,416,660,76),BackColor=Color.FromArgb(255,250,246)};
      Controls.Add(foot);
      if(mode=="Resize"){
        var edit=MakeButton("单项调整…",24,18,126,40);
        edit.Name="Edit";
        edit.DialogResult=DialogResult.Retry;
        foot.Controls.Add(edit);
        foot.Controls.Add(new Label{Text="或统一所有指针大小 →",
          Bounds=new Rectangle(163,18,204,39),Font=body,ForeColor=muted,TextAlign=ContentAlignment.MiddleLeft});
      } else {
        foot.Controls.Add(new Label{Text="应用前会备份原指针和大小",
          Bounds=new Rectangle(23,18,335,39),Font=body,ForeColor=muted,TextAlign=ContentAlignment.MiddleLeft});
      }
      var cancel=MakeButton("取消",371,18,100,40);
      cancel.DialogResult=DialogResult.Cancel;
      confirm=MakeButton(mode=="Resize" ? "统一大小":"安装并应用",481,18,155,40);
      foot.Controls.Add(cancel);
      foot.Controls.Add(confirm);
      StyleButton(confirm,true);
      confirm.DialogResult=DialogResult.OK;
      CancelButton=cancel; AcceptButton=confirm;
      foot.SendToBack();
      UpdatePreview();
      Shown+=delegate {confirm.Focus();};
    }
    void LabelAt(string text,int x,int y,int w,int h,Font font,Color color) {
      var label=new Label {Text=text,Bounds=new Rectangle(x,y,w,h),Font=font,ForeColor=color,
        BackColor=Color.White,TextAlign=ContentAlignment.MiddleLeft};
      Controls.Add(label);
    }
    void StyleButton(Button b,bool active) {
      b.BackColor=active ? blue: Color.White;
      b.ForeColor=active ? Color.White:ink;
      b.FlatAppearance.BorderColor=active ? blue:Color.FromArgb(211,211,247);
      b.FlatAppearance.MouseOverBackColor=active ? Color.FromArgb(36,80,167):Color.FromArgb(224,240,255);
      b.Font=active ? bold:body;
    }
    Button MakeButton(string text,int x,int y,int w,int h) {
      var b=new Button{Text=text,Bounds=new Rectangle(x,y,w,h),FlatStyle=FlatStyle.Flat,
        Cursor=Cursors.Hand,UseVisualStyleBackColor=false};
      StyleButton(b,false);
      Controls.Add(b);
      return b;
    }
    void UpdatePreview() {
      for(int i=0;i<options.Length;i++) StyleButton(options[i],presets[i]==Pixels);
      preview.SetPixels(Pixels);
    }
    protected override void Dispose(bool disposing) {
      if(disposing && logo!=null && logo.Image!=null){logo.Image.Dispose();logo.Image=null;}
      base.Dispose(disposing);
      if(disposing) {body.Dispose();heading.Dispose();bold.Dispose();}
    }
  }
}
