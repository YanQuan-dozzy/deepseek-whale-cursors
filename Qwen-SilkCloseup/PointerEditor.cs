// SPDX-License-Identifier: GPL-3.0-only
// Compiled in memory by Theme.ps1. The form never writes to the registry.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;

namespace WhaleTools {
  internal static class Native {
    [DllImport("user32.dll",CharSet=CharSet.Unicode,ExactSpelling=true)]
    internal static extern IntPtr LoadImageW(IntPtr module,string file,uint type,int w,int h,uint flags);
    [DllImport("user32.dll")] internal static extern IntPtr LoadCursorW(IntPtr module,IntPtr id);
    [DllImport("user32.dll")] internal static extern bool DestroyCursor(IntPtr handle);
    [DllImport("user32.dll")] internal static extern bool DrawIconEx(IntPtr dc,int x,int y,IntPtr icon,int w,int h,uint frame,IntPtr brush,uint flags);
    [StructLayout(LayoutKind.Sequential)]
    struct IconInfo {public int Icon,X,Y;public IntPtr Mask,Color;}
    [StructLayout(LayoutKind.Sequential)]
    struct BitmapInfo {public int Type,Width,Height,Pitch;public ushort Planes,Depth;public IntPtr Data;}
    [DllImport("user32.dll")] static extern bool GetIconInfo(IntPtr h,out IconInfo i);
    [DllImport("gdi32.dll",ExactSpelling=true)] static extern int GetObjectW(IntPtr bm,int size,out BitmapInfo data);
    [DllImport("gdi32.dll")] static extern int GetBitmapBits(IntPtr bm,int len,byte[] data);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr handle);
    internal static IntPtr Load(string filename,int pixels) {
      var h=LoadImageW(IntPtr.Zero,filename,2,pixels,pixels,16);
      if(h==IntPtr.Zero)throw new InvalidDataException("无法加载指针文件 "+filename);
      return h;
    }
    // Default I-beam and crosshair have no file. Capture their live monochrome
    // masks so changing the arrow never substitutes a different text cursor.
    internal static byte[] SystemMask(int id) {
      IconInfo i;
      if(!GetIconInfo(LoadCursorW(IntPtr.Zero,new IntPtr(id)),out i))return null;
      try {
        if(i.Color!=IntPtr.Zero)return null;
        BitmapInfo bm;
        if(GetObjectW(i.Mask,Marshal.SizeOf(typeof(BitmapInfo)),out bm)==0)return null;
        int n=bm.Width,pitch=((n+31)/32)*4;
        if(n<16 || n>128 || bm.Height!=n*2 || bm.Depth!=1 || bm.Pitch<(n+7)/8)return null;
        int len=bm.Pitch*2*n;
        byte[] planes=new byte[len];
        if(GetBitmapBits(i.Mask,len,planes)!=len)return null;
        using(var stream=new MemoryStream())
        using(var b=new BinaryWriter(stream)) {
          b.Write((short)0);b.Write((short)2);b.Write((short)1);
          b.Write((byte)n);b.Write((byte)n);b.Write((short)0);
          b.Write((short)i.X);b.Write((short)i.Y);b.Write(pitch*2*n+48);b.Write(22);
          b.Write(40);b.Write(n);b.Write(n*2);b.Write((short)1);b.Write((short)1);
          b.Write(0);b.Write(pitch*2*n);b.Write(new byte[16]);b.Write(0);b.Write(0xffffff);
          int bytes=(n+7)/8;
          for(int row=2*n-1;row>=0;row--){
            b.Write(planes,row*bm.Pitch,bytes);
            b.Write(new byte[pitch-bytes]);
          }
          return stream.ToArray();
        }
      } finally {
        if(i.Mask!=IntPtr.Zero)DeleteObject(i.Mask);
        if(i.Color!=IntPtr.Zero)DeleteObject(i.Color);
      }
    }
  }

  public sealed class Choice {
    public readonly string Label,Path,Family;
    public readonly int SystemId;
    public Choice(string label,string file,string family,int systemId=0) {
      Label=label;Path=file;Family=family;SystemId=systemId;
    }
    public override string ToString() {return Label;}
    public bool Same(Choice other) {
      return String.Equals(Path,other.Path,StringComparison.OrdinalIgnoreCase) && SystemId==other.SystemId;
    }
  }

  public sealed class Item {
    public string Id,Title,Raw;
    public int InitialSize,Pixels;
    public Choice Initial,Selected;
    public List<Choice> Options = new List<Choice>();
    public bool Dirty {get{return InitialSize!=Pixels || !Initial.Same(Selected);}}
    public void Undo() {Selected=Initial;Pixels=InitialSize;}
    public void Import(string file) {
      string ext=Path.GetExtension(file).ToLowerInvariant();
      if(ext!=".ani" && ext!=".cur")throw new ArgumentException("请选择 .cur 或 .ani 文件。");
      string path=Path.GetFullPath(file);
      Native.DestroyCursor(Native.Load(path,Pixels));
      Selected=new Choice("自选 · "+Path.GetFileName(path),path,"File");
    }
  }

  public sealed class PointerSet {
    static readonly string[] labels={"正常选择","帮助选择","后台运行","忙碌","精确选择","文本选择","手写","不可用","垂直调整","水平调整","对角调整 ↘","对角调整 ↗","移动","候选选择","链接选择","位置选择","个人选择"};
    static readonly string[] defaults={"aero_arrow.cur","aero_helpsel.cur","aero_working.ani","aero_busy.ani","cross_i.cur","beam_i.cur","aero_pen.cur","aero_unavail.cur","aero_ns.cur","aero_ew.cur","aero_nwse.cur","aero_nesw.cur","aero_move.cur","aero_up.cur","aero_link.cur","aero_pin.cur","aero_person.cur"};
    readonly string cache;
    readonly int initialBase;
    readonly string localFamily;
    public readonly Item[] Items;
    public int ChangedCount {get{return Items.Count(i=>i.Dirty);}}
    public int Canvas {get{return Math.Max(32,Items.Max(i=>i.Pixels));}}
    static readonly System.Collections.Generic.Dictionary<string,string> Families =
      new System.Collections.Generic.Dictionary<string,string> {
        {"GPT-DragonCloseup", "GPT · 头像"},
        {"GPT-DragonFull", "GPT · 全身"},
        {"Grok-CrownCloseup", "Grok · 头像"},
        {"Grok-CrownFull", "Grok · 全身"},
        {"Gemini-StarCloseup", "Gemini · 头像"},
        {"Gemini-StarFull", "Gemini · 全身"},
        {"Qwen-SilkCloseup", "Qwen · 头像"},
        {"Qwen-SilkFull", "Qwen · 全身"},
        {"MiniMax-StudioCloseup", "MiniMax · 头像"},
        {"MiniMax-StudioFull", "MiniMax · 全身"}
      };
    public static string Title(string key) {return Families[key];}
    static string Display(string family,string file) {
      if(family=="System")return "Windows 默认";
      if(family=="File")return "自选文件 · "+(file.EndsWith(".ani",StringComparison.OrdinalIgnoreCase)?"动态":"静态");
      return Title(family)+(file.EndsWith(".ani",StringComparison.OrdinalIgnoreCase)?" · 动态":" · 静态");
    }
    public PointerSet(string root,string home,string local,string[] ids,string[] paths,int current) {
      cache=Path.Combine(local,"AI-GijinkaCursors","Items");
      initialBase=current;
      localFamily=home;
      string windows=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"Cursors");
      Items=new Item[ids.Length];
      for(int j=0;j<ids.Length;j++){
        Item item=Items[j]=new Item{Id=ids[j],Title=labels[j],Raw=paths[j]??"",InitialSize=current};
        string systemFile=Path.Combine(windows,defaults[j]);
        string path=Environment.ExpandEnvironmentVariables(item.Raw);
        string family="File";
        int systemId=0;
        if(String.IsNullOrWhiteSpace(path)){
          path=systemFile;family="System";
          systemId=ids[j]=="IBeam"?32513:ids[j]=="Crosshair"?32515:0;
        } else if(path.StartsWith(cache+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase)){
          var match=Regex.Match(path.Substring(cache.Length+1),@"^(GPT-DragonCloseup|GPT-DragonFull|Grok-CrownCloseup|Grok-CrownFull|Gemini-StarCloseup|Gemini-StarFull|Qwen-SilkCloseup|Qwen-SilkFull|MiniMax-StudioCloseup|MiniMax-StudioFull|File|System)\\[a-f0-9]{64}\\(\d+)-(\d+)\.(cur|ani)$");
          if(match.Success) {
            int w=int.Parse(match.Groups[2].Value),canvas=int.Parse(match.Groups[3].Value);
            string original=Path.Combine(Path.GetDirectoryName(path),"source"+Path.GetExtension(path));
            if(File.Exists(original) && canvas>0 && w<=canvas){
              family=match.Groups[1].Value;path=original;
              item.InitialSize=Math.Max(16,Math.Min(128,(int)Math.Round(w*current/(double)canvas)));
            }
          }
        } else if(path.StartsWith(windows+"\\",StringComparison.OrdinalIgnoreCase))family="System";
        else {
          foreach(string key in Families.Keys)
            if(path.StartsWith(Path.Combine(local,key)+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase)){
              family=key; break;
            }
        }
        item.Initial=new Choice(Display(family,path),path,family,systemId);
        item.Undo();
        AddFamily(item,root,localFamily,false);
        foreach(string other in Families.Keys) {
          if(other==localFamily)continue;
          string neighbor=Path.Combine(Directory.GetParent(root).FullName,other);
          if(Directory.Exists(Path.Combine(neighbor,"Cursors")))AddFamily(item,neighbor,other,false);
          else AddFamily(item,Path.Combine(local,other),other,true);
        }
        if(File.Exists(systemFile)) item.Options.Add(new Choice("Windows 默认",systemFile,"System",systemId));
      }
    }
    static void AddFamily(Item item,string folder,string family,bool installed) {
      foreach(bool motion in new[]{true,false}){
        string file=Path.Combine(folder,installed?"":motion?"Motion":"Cursors",item.Id+(motion?".ani":".cur"));
        if(File.Exists(file))item.Options.Add(new Choice(Display(family,file),file,family));
      }
    }
    public void Select(string id,string style,int size,string file) {
      Item item=Items.FirstOrDefault(i=>i.Id.Equals(id,StringComparison.OrdinalIgnoreCase));
      if(item==null)throw new ArgumentException("未知指针用途 "+id);
      if(size!=0 && (size<16 || size>128))throw new ArgumentOutOfRangeException("size");
      if(size!=0)item.Pixels=size;
      switch(style.ToLowerInvariant()) {
        case "keep":break;
        case "file":item.Import(file);break;
        case "windows":item.Selected=item.Options.FirstOrDefault(c=>c.Family=="System");break;
        case "motion":case "static":
          item.Selected=item.Options.FirstOrDefault(c=>c.Family==localFamily && c.Path.EndsWith(style.Equals("Motion",StringComparison.OrdinalIgnoreCase)?".ani":".cur"));
          break;
        default:throw new ArgumentException("未知样式 "+style);
      }
      if(item.Selected==null)throw new ArgumentException(item.Title+"没有所选样式。");
    }
    static void WriteOnce(string dest,byte[] data) {
      if(File.Exists(dest))return;
      string tmp=dest+"."+Guid.NewGuid().ToString("N")+".tmp";
      try {File.WriteAllBytes(tmp,data);File.Move(tmp,dest);}
      finally {if(File.Exists(tmp))File.Delete(tmp);}
    }
    // A content-addressed copy keeps custom files and unscaled sources available
    // after moving a package. Repeated edits never resample a padded bitmap.
    string Prepare(Item item,int canvas) {
      if(!item.Dirty && initialBase==canvas)return item.Raw;
      var selected=item.Selected;
      var info=new FileInfo(selected.Path);
      byte[] data=selected.SystemId!=0?Native.SystemMask(selected.SystemId):null;
      if(data==null){
        if(!info.Exists || info.Length>64*1024*1024)throw new IOException("文件不存在或超过 64 MB。\n"+info.FullName);
        data=File.ReadAllBytes(selected.Path);
      }
      string hash;
      using(var sha=SHA256.Create())hash=BitConverter.ToString(sha.ComputeHash(data)).Replace("-","").ToLowerInvariant();
      string folder=Path.Combine(cache,selected.Family,hash);
      string ext=info.Extension.ToLowerInvariant();
      if(ext!=".cur" && ext!=".ani")throw new InvalidDataException("需要 CUR 或 ANI 文件。");
      Directory.CreateDirectory(folder);
      string dest=Path.Combine(folder,item.Pixels+"-"+canvas+ext);
      WriteOnce(Path.Combine(folder,"source"+ext),data);
      if(!File.Exists(dest)){
        byte[] output=item.Pixels==canvas?data:CursorCodec.Compose(data,item.Pixels,canvas);
        WriteOnce(dest,output);
      }
      Native.DestroyCursor(Native.Load(dest,canvas));
      return dest;
    }
    public string[] PrepareAll() {
      int canvas=Canvas;
      if(canvas>128)throw new InvalidOperationException("请先把系统指针调整到 128 px 或以下。");
      var paths=new string[Items.Length];
      for(int i=0;i<Items.Length;i++){
        try {paths[i]=Prepare(Items[i],canvas);}
        catch(Exception ex){
          throw new IOException("无法处理“"+Items[i].Title+"”。请为这一项选择其他指针。\n"+ex.Message,ex);
        }
      }
      return paths;
    }
  }
  sealed class LiveSample : IDisposable {
    readonly IntPtr cursor;
    readonly bool owned;
    readonly int size;
    readonly int[] ends;
    internal LiveSample(Choice choice,int pixels) {
      size=pixels;
      owned=choice.SystemId==0;
      cursor=owned ? Native.Load(choice.Path,size) : Native.LoadCursorW(IntPtr.Zero,new IntPtr(choice.SystemId));
      if(!choice.Path.EndsWith(".ani",StringComparison.OrdinalIgnoreCase))return;
      // Read RIFF timing without assuming a fixed chunk order.
      try {
        using(var f=new BinaryReader(File.OpenRead(choice.Path))) {
          var s=f.BaseStream;
          int count=0,rate=6;
          long timings=0; int timingCount=0;
          for(long pos=12;pos+8<=s.Length;){
            s.Position=pos;
            int tag=f.ReadInt32(),n=f.ReadInt32();
            if(n<0 || n>s.Length-s.Position)break;
            if(tag==0x68696e61 && n>=36) {
              s.Position+=8;count=f.ReadInt32();s.Position+=16;rate=f.ReadInt32();
            }else if(tag==0x65746172) {timings=s.Position;timingCount=n/4;}
            pos+=8L+n+(n&1);
          }
          if(count<1||count>1024)return;
          ends=new int[count];s.Position=timings;
          for(int j=0;j<count;j++)ends[j]=(j==0?0:ends[j-1])+Math.Max(1,Math.Min(36000,j<timingCount?f.ReadInt32():rate));
        }
      } catch(IOException) {ends=null;}
    }
    internal void Paint(IntPtr dc,int cx,int cy,long ms) {
      uint frame=0;
      if(ends!=null){
        long tick=ms*60/1000%ends[ends.Length-1];
        while(frame+1<ends.Length && tick>=ends[frame])frame++;
      }
      if(!Native.DrawIconEx(dc,cx-size/2,cy-size/2,cursor,size,size,frame,IntPtr.Zero,3))
        Native.DrawIconEx(dc,cx-size/2,cy-size/2,cursor,size,size,0,IntPtr.Zero,3);
    }
    public void Dispose(){if(owned && cursor!=IntPtr.Zero)Native.DestroyCursor(cursor);}
  }

  sealed class Comparison : Panel {
    readonly Timer timer=new Timer{Interval=40};
    readonly Stopwatch clock=Stopwatch.StartNew();
    LiveSample left,right;
    int before,after;
    public bool Dark;
    public Comparison(){
      DoubleBuffered=true;
      timer.Tick+=delegate{Invalidate();};
    }
    public void RefreshItem(Item item){
      timer.Stop();
      if(left!=null)left.Dispose();
      if(right!=null)right.Dispose();
      left=right=null;
      before=item.InitialSize;after=item.Pixels;
      try {left=new LiveSample(item.Initial,before);} catch(InvalidDataException){}
      try {right=new LiveSample(item.Selected,after);} catch(InvalidDataException){}
      clock.Restart();
      if(item.Initial.Path.EndsWith(".ani")||item.Selected.Path.EndsWith(".ani"))timer.Start();
      Invalidate();
    }
    protected override void OnPaint(PaintEventArgs e){
      var g=e.Graphics;
      var ink=Dark?Color.FromArgb(218,231,255):Color.FromArgb(47,76,121);
      g.Clear(Dark?Color.FromArgb(23,40,75):Color.FromArgb(240,246,255));
      using(var pen=new Pen(Color.FromArgb(45,ink)))g.DrawLine(pen,Width/2,18,Width/2,Height-18);
      for(int k=0;k<2;k++){
        string label=(k==0?"当前    "+before:"调整后    "+after)+" px";
        var flags=TextFormatFlags.HorizontalCenter|TextFormatFlags.VerticalCenter;
        TextRenderer.DrawText(g,label,Font,new Rectangle(k*Width/2,Height-37,Width/2,27),ink,flags);
        if((k==0?left:right)==null)TextRenderer.DrawText(g,"无法预览",Font,new Rectangle(k*Width/2,0,Width/2,Height-36),ink,flags);
      }
      IntPtr dc=g.GetHdc();
      try{
        if(left!=null)left.Paint(dc,Width/4,(Height-34)/2,clock.ElapsedMilliseconds);
        if(right!=null)right.Paint(dc,3*Width/4,(Height-34)/2,clock.ElapsedMilliseconds);
      }finally{g.ReleaseHdc(dc);}
    }
    protected override void Dispose(bool disposing){
      if(disposing){timer.Dispose();if(left!=null)left.Dispose();if(right!=null)right.Dispose();}
      base.Dispose(disposing);
    }
  }

  public sealed class PointerEditor : Form {
    public string[] Prepared {get;private set;}
    readonly PointerSet model;
    readonly ListBox list;
    readonly ComboBox styles;
    readonly NumericUpDown number;
    readonly Comparison compare;
    readonly Label status,title;
    readonly Button apply,undo;
    readonly List<Button> quick=new List<Button>();
    readonly Font normal,small,bold,large;
    readonly Color ink=Color.FromArgb(27,48,88),accent=Color.FromArgb(53,77,158),muted=Color.FromArgb(78,98,134);
    bool loading;
    Item Selected { get { return model.Items[list.SelectedIndex]; } }

    public PointerEditor(PointerSet set,string theme) {
      theme=PointerSet.Title(theme);
      model=set;Text=theme+"  ·  单项调整";
      StartPosition=FormStartPosition.CenterScreen;
      AutoScaleMode=AutoScaleMode.None; FormBorderStyle=FormBorderStyle.FixedDialog;
      MaximizeBox=false;MinimizeBox=false;ShowIcon=false;
      BackColor=Color.White;ClientSize=new Size(844,622);
      normal=new Font("Microsoft YaHei UI",14,FontStyle.Regular,GraphicsUnit.Pixel);
      small=new Font("Microsoft YaHei UI",13,FontStyle.Regular,GraphicsUnit.Pixel);
      bold=new Font("Microsoft YaHei UI",15,FontStyle.Bold,GraphicsUnit.Pixel);
      large=new Font("Microsoft YaHei UI",21,FontStyle.Bold,GraphicsUnit.Pixel);
      Font=normal;
      Caption("单项调整",20,12,135,34,large,ink);
      Caption("选择左侧用途，再更换样式或大小。可以一次调整多项。",21,45,660,25,normal,muted);
      Caption(theme,644,16,179,29,bold,accent).TextAlign=ContentAlignment.MiddleRight;
      Caption("指针用途",26,85,113,26,bold,ink);
      Caption("样式",132,85,92,26,bold,ink);
      Caption("像素",282,85,55,26,bold,ink);
      list=new ListBox {Name="Roles",Bounds=new Rectangle(20,117,316,425),DrawMode=DrawMode.OwnerDrawFixed,
        ItemHeight=25,BorderStyle=BorderStyle.None,IntegralHeight=false,AccessibleName="指针用途"};
      foreach(var item in model.Items)list.Items.Add(item.Title);
      list.DrawItem+=DrawRow;
      Controls.Add(list);
      title=Caption("",365,84,280,29,bold,ink);
      var background=ButtonAt("深色预览",719,80,105,33);
      background.Name="Background";
      compare=new Comparison {Bounds=new Rectangle(367,122,457,176),Font=normal};
      Controls.Add(compare);
      background.Click+=delegate{
        compare.Dark=!compare.Dark;compare.Invalidate();
        background.Text=compare.Dark?"浅色预览":"深色预览";
      };
      Caption("样式",365,307,100,28,bold,ink);
      styles=new ComboBox {Name="Style",DropDownStyle=ComboBoxStyle.DropDownList,Font=normal,
        Bounds=new Rectangle(367,342,320,32),DropDownWidth=435,AccessibleName="指针样式"};
      Controls.Add(styles);
      var browse=ButtonAt("从文件选择…",696,337,128,35);
      browse.Click+=delegate {
        using(var open=new OpenFileDialog {Title="选择本地指针文件",Filter="Windows 指针 (*.cur;*.ani)|*.cur;*.ani",CheckFileExists=true,RestoreDirectory=true}){
          if(open.ShowDialog(this)!=DialogResult.OK)return;
          try {Selected.Import(open.FileName);LoadRow();}
          catch(Exception ex){MessageBox.Show(this,ex.Message,"无法加载",MessageBoxButtons.OK,MessageBoxIcon.Warning);}
        }
      };
      Caption("大小",365,389,125,28,bold,ink);
      Caption("自定义",647,388,62,30,normal,muted);
      number=new NumericUpDown{Name="Pixels",Bounds=new Rectangle(710,390,83,30),Minimum=16,Maximum=128,Font=bold,
          AccessibleName="单项大小，16 至 128 像素",TextAlign=HorizontalAlignment.Center};
      Controls.Add(number);
      Caption("px",800,388,29,30,normal,muted);
      foreach(int px in new[]{24,32,40,48,56,64,80,96,128}){
        var b=ButtonAt(px.ToString(),367+quick.Count*51,429,48,36);
        b.Click+=delegate{number.Value=px;};
        quick.Add(b);
      }
      undo=ButtonAt("撤销此项修改",367,495,139,35);
      undo.Name="Undo";
      undo.Click+=delegate{Selected.Undo();LoadRow();};
      Caption("圆点表示本次待应用的修改",520,495,304,35,small,muted);
      status=Caption("",19,561,540,41,normal,muted);
      var cancel=ButtonAt("取消",571,563,94,39);
      cancel.DialogResult=DialogResult.Cancel; CancelButton=cancel;
      apply=ButtonAt("应用修改",675,563,149,39);
      apply.Name="Apply"; apply.DialogResult=DialogResult.OK;AcceptButton=apply;
      FormClosing+=delegate(object sender,FormClosingEventArgs e) {
        if(DialogResult!=DialogResult.OK)return;
        try { UseWaitCursor=true; Prepared=model.PrepareAll(); }
        catch(IOException ex){
          e.Cancel=true;
          MessageBox.Show(this,ex.Message,"未更改系统指针",MessageBoxButtons.OK,MessageBoxIcon.Warning);
        } finally {UseWaitCursor=false;}
      };
      list.SelectedIndexChanged+=delegate{LoadRow();};
      styles.SelectedIndexChanged+=delegate{
        if(loading||styles.SelectedIndex<0)return;
        Selected.Selected=styles.SelectedIndex==0?Selected.Initial:(Choice)styles.SelectedItem;
        Redraw();
      };
      number.ValueChanged+=delegate{if(!loading){Selected.Pixels=(int)number.Value;Redraw();}};
      list.SelectedIndex=0;
    }
    void LoadRow(){
      loading=true;
      try {
        var cur=Selected;
        title.Text=cur.Title+"    /    "+cur.Id;
        styles.Items.Clear();styles.Items.Add("保持当前样式 · "+cur.Initial.Label);
        foreach(var choice in cur.Options)styles.Items.Add(choice);
        if(cur.Selected!=cur.Initial && !styles.Items.Contains(cur.Selected))styles.Items.Add(cur.Selected);
        styles.SelectedIndex=cur.Selected==cur.Initial?0:styles.Items.IndexOf(cur.Selected);
        number.Value=cur.Pixels;
      }finally{loading=false;}
      Redraw();
    }
    void Redraw(){
      int changes=model.ChangedCount;
      compare.RefreshItem(Selected);
      list.Invalidate();
      foreach(var b in quick)ColorButton(b,b.Text==Selected.Pixels.ToString());
      undo.Enabled=Selected.Dirty;
      apply.Enabled=changes>0;ColorButton(apply,changes>0);
      status.Text=changes==0?"尚未修改。关闭窗口不会更改设置。":
        "已修改 "+changes+" 项，其他指针保持原有样式和显示大小。";
    }
    void DrawRow(object sender,DrawItemEventArgs e) {
      if(e.Index<0)return;
      var item=model.Items[e.Index];
      bool selected=(e.State&DrawItemState.Selected)!=0;
      using(var fill=new SolidBrush(selected?Color.FromArgb(212,226,251):
             e.Index%2==0?Color.FromArgb(247,249,253):Color.White)) e.Graphics.FillRectangle(fill,e.Bounds);
      if(item.Dirty)using(var brush=new SolidBrush(accent))e.Graphics.FillEllipse(brush,3,e.Bounds.Top+10,6,6);
      var flags=TextFormatFlags.VerticalCenter|TextFormatFlags.EndEllipsis|TextFormatFlags.NoPrefix;
      TextRenderer.DrawText(e.Graphics,item.Title,normal,new Rectangle(10,e.Bounds.Top,101,25),selected?accent:ink,flags);
      TextRenderer.DrawText(e.Graphics,item.Selected.Label,small,new Rectangle(112,e.Bounds.Top,138,25),muted,flags);
      TextRenderer.DrawText(e.Graphics,item.Pixels.ToString(),normal,new Rectangle(251,e.Bounds.Top,56,25),ink,flags|TextFormatFlags.HorizontalCenter);
    }
    Label Caption(string text,int x,int y,int w,int h,Font font,Color color) {
      var label=new Label {Text=text,Font=font,ForeColor=color,Bounds=new Rectangle(x,y,w,h),TextAlign=ContentAlignment.MiddleLeft};
      Controls.Add(label);return label;
    }
    void ColorButton(Button b,bool selected){
      b.ForeColor=selected?Color.White:ink;b.BackColor=selected?accent:Color.White;
      b.FlatAppearance.BorderColor=selected?accent:Color.FromArgb(194,211,238);
      b.FlatAppearance.MouseOverBackColor=selected?Color.FromArgb(37,77,165):Color.FromArgb(229,240,255);
    }
    Button ButtonAt(string text,int x,int y,int w,int h){
      var b=new Button {Text=text,Bounds=new Rectangle(x,y,w,h),Font=normal,FlatStyle=FlatStyle.Flat,Cursor=Cursors.Hand};
      ColorButton(b,false);Controls.Add(b);return b;
    }
    protected override void Dispose(bool disposing){
      base.Dispose(disposing);
      if(disposing){normal.Dispose();small.Dispose();bold.Dispose();large.Dispose();}
    }
  }

  // Windows scales all cursor resources to one base size. Pack a smaller image at
  // the top left of an otherwise transparent canvas, with its own scaled hotspot.
  public static class CursorCodec {
    static void Require(bool ok) {
      if (!ok) throw new InvalidDataException("指针格式不受支持，或文件不完整。");
    }
    static ushort U16(byte[] d,int i) { return BitConverter.ToUInt16(d,i); }
    static int I32(byte[] d,int i) { return BitConverter.ToInt32(d,i); }
    static string Tag(byte[] d,int i) { return Encoding.ASCII.GetString(d,i,4); }
    static int Stride(int n,int depth) { return ((n*depth+31)/32)*4; }
    static int ScaleHot(int pos,int src,int target) {
      return Math.Min(target-1,(int)Math.Round((pos+.5)*target/src-.5,MidpointRounding.AwayFromZero));
    }
    static int Bit(byte[] data,int row,int x) { return (data[row+x/8]>>(7-x%8))&1; }
    static void ClearBit(byte[] data,int row,int x) { data[row+x/8]&=(byte)~(128>>(x%8)); }
    static void SetBit(byte[] data,int row,int x) { data[row+x/8]|=(byte)(128>>(x%8)); }

    static byte[] Frame(byte[] data,int size,int canvas) {
      Require(data.Length>=22 && U16(data,0)==0 && U16(data,2)==2);
      int count=U16(data,4),chosen=-1,best=int.MaxValue;
      Require(count>0 && 6+count*16<=data.Length);
      for(int i=0;i<count;i++) {
        int k=6+i*16,w=data[k]==0?256:data[k],h=data[k+1]==0?256:data[k+1];
        if (w!=h) continue;
        // Prefer an exact layer; otherwise reduce a larger one before enlarging.
        int distance=w>=size?w-size:256+size-w;
        if(distance<best) {best=distance;chosen=k;}
      }
      Require(chosen>=0);
      int n=data[chosen]==0?256:data[chosen],start=I32(data,chosen+12),len=I32(data,chosen+8);
      Require(start>=6+count*16 && len>=32 && start<=data.Length-len);
      int hx=U16(data,chosen+4),hy=U16(data,chosen+6);
      Require(hx<n && hy<n);
      int depth=32;
      byte[] pixels=null;
      int mask=-1,maskPitch=Stride(n,1);
      bool hasAlpha=false;
      if (data[start]==137 && Tag(data,start+1)=="PNG\r") {
        Require(I32(data,start+16)==IPAddressOrder(n) && I32(data,start+20)==IPAddressOrder(n));
        using(var stream=new MemoryStream(data,start,len))
        using(var png=new Bitmap(stream)) {
          Require(png.Width==n && png.Height==n);
          pixels=ReadPixels(png); hasAlpha=true;
        }
      } else {
        int header=I32(data,start);
        Require(header>=40 && header<=len && I32(data,start+4)==n && I32(data,start+8)==2*n &&
                U16(data,start+12)==1 && I32(data,start+16)==0);
        depth=U16(data,start+14);
        Require(depth==1 || depth==32);
        int xor=start+header+(depth==1?8:0);
        mask=xor+Stride(n,depth)*n;
        Require(mask+maskPitch*n<=start+len);
        if(depth==32) {
          pixels=new byte[n*n*4];
          for(int y=0;y<n;y++) Buffer.BlockCopy(data,xor+(n-y-1)*n*4,pixels,y*n*4,n*4);
          for(int j=3;j<pixels.Length;j+=4) if(pixels[j]!=0) {hasAlpha=true;break;}
          if(!hasAlpha) {
            for(int y=0;y<n;y++)for(int x=0;x<n;x++)
              pixels[(y*n+x)*4+3]=(byte)(Bit(data,mask+(n-1-y)*maskPitch,x)==1?0:255);
          }
        }
      }
      int outPitch=Stride(canvas,1),colorPitch=Stride(canvas,depth);
      byte[] color=new byte[canvas*colorPitch],alpha=Enumerable.Repeat((byte)255,canvas*outPitch).ToArray();
      if(depth==1) {
        // Keep both AND and XOR planes, including invert-on-background pixels.
        int xor=mask-maskPitch*n;
        for(int y=0;y<size;y++)for(int x=0;x<size;x++){
          int srcY=n-1-(int)((y+.5)*n/size),srcX=(int)((x+.5)*n/size),dstY=canvas-y-1;
          if(Bit(data,xor+srcY*maskPitch,srcX)!=0) SetBit(color,dstY*colorPitch,x);
          if(Bit(data,mask+srcY*maskPitch,srcX)==0) ClearBit(alpha,dstY*outPitch,x);
        }
      } else {
        if(n!=size) pixels=Resize(pixels,n,size);
        for(int y=0;y<size;y++){
          int row=canvas-1-y;
          Buffer.BlockCopy(pixels,4*y*size,color,row*colorPitch,4*size);
          for(int x=0;x<size;x++) if(pixels[(y*size+x)*4+3]>0) ClearBit(alpha,row*outPitch,x);
        }
      }
      using(var stream=new MemoryStream())
      using(var b=new BinaryWriter(stream)){
        b.Write((short)0); b.Write((short)2); b.Write((short)1);
        b.Write((byte)canvas); b.Write((byte)canvas); b.Write((short)0);
        b.Write((short)ScaleHot(hx,n,size)); b.Write((short)ScaleHot(hy,n,size));
        b.Write(40+(depth==1?8:0)+color.Length+alpha.Length); b.Write(22);
        b.Write(40); b.Write(canvas); b.Write(2*canvas); b.Write((short)1); b.Write((short)depth);
        b.Write(0); b.Write(color.Length); b.Write(new byte[16]);
        if(depth==1) b.Write(data,start+I32(data,start),8);
        b.Write(color); b.Write(alpha);
        return stream.ToArray();
      }
    }
    static int IPAddressOrder(int n) {return System.Net.IPAddress.HostToNetworkOrder(n);}
    static byte[] ReadPixels(Bitmap image) {
      var bytes=new byte[image.Width*image.Height*4];
      var data=image.LockBits(new Rectangle(0,0,image.Width,image.Height),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);
      try {for(int y=0;y<image.Height;y++)Marshal.Copy(IntPtr.Add(data.Scan0,y*data.Stride),bytes,y*image.Width*4,image.Width*4);}
      finally{image.UnlockBits(data);}
      return bytes;
    }
    static byte[] Resize(byte[] pixels,int n,int size) {
      using(var src=new Bitmap(n,n,PixelFormat.Format32bppArgb))
      using(var dst=new Bitmap(size,size,PixelFormat.Format32bppArgb)) {
        var raw=src.LockBits(new Rectangle(0,0,n,n),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb);
        try {Marshal.Copy(pixels,0,raw.Scan0,pixels.Length);} finally {src.UnlockBits(raw);}
        using(var g=Graphics.FromImage(dst)){
          g.CompositingMode=CompositingMode.SourceCopy;
          g.InterpolationMode=InterpolationMode.HighQualityBicubic;
          g.PixelOffsetMode=PixelOffsetMode.HighQuality;
          g.DrawImage(src,new Rectangle(0,0,size,size),0,0,n,n,GraphicsUnit.Pixel);
        }
        return ReadPixels(dst);
      }
    }
    static void Chunk(BinaryWriter b,string tag,byte[] bytes) {
      b.Write(Encoding.ASCII.GetBytes(tag)); b.Write(bytes.Length); b.Write(bytes);
      if((bytes.Length&1)!=0)b.Write((byte)0);
    }
    static byte[] Chunks(byte[] data,int offset,int limit,int size,int canvas,bool frames) {
      using(var stream=new MemoryStream())
      using(var b=new BinaryWriter(stream)){
        int icons=0;
        if(frames)b.Write(Encoding.ASCII.GetBytes("fram"));
        while(offset<limit){
          Require(limit-offset>=8);
          string tag=Tag(data,offset);
          int n=I32(data,offset+4);offset+=8;
          Require(n>=0 && n<=limit-offset);
          if(tag=="LIST" && n>=4 && Tag(data,offset)=="fram" && !frames) {
            Chunk(b,tag,Chunks(data,offset+4,offset+n,size,canvas,true));
          } else {
            byte[] part=new byte[n];Buffer.BlockCopy(data,offset,part,0,n);
            if(tag=="icon" && frames){
              Require(++icons<=512);
              part=Frame(part,size,canvas);
            } else if(tag=="anih" && !frames) {
              Require(n>=36 && (I32(part,32)&1)!=0);
              Array.Clear(part,12,8);
            }
            Chunk(b,tag,part);
          }
          offset+=n+(n&1);
        }
        Require(offset==limit && (!frames || icons>0));
        return stream.ToArray();
      }
    }
    public static byte[] Compose(byte[] original,int size,int canvas) {
      Require(size>=16 && canvas>=size && canvas<=255 && original.Length>=22);
      if(Tag(original,0)!="RIFF")return Frame(original,size,canvas);
      Require(Tag(original,8)=="ACON" && I32(original,4)==original.Length-8);
      // Keep timing, sequence and metadata chunks in their original order.
      byte[] body=Chunks(original,12,original.Length,size,canvas,false);
      using(var stream=new MemoryStream())
      using(var b=new BinaryWriter(stream)){
        b.Write(Encoding.ASCII.GetBytes("RIFF"));b.Write(body.Length+4);
        b.Write(Encoding.ASCII.GetBytes("ACON"));b.Write(body);
        return stream.ToArray();
      }
    }
  }
}
