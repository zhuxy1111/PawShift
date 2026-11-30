// PawShift portable for Windows 10/11. C# 5 / .NET Framework, no external packages.
// Key polling observes only pressed/released state; it never reads or stores typed text.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace PawShift
{
    internal static class Pets
    {
        public static readonly string[] Originals = { "whiteCat", "brownCat", "blackCat", "golden", "samoyed", "collie" };
        public static readonly string[] Names = { "Mochi", "Cocoa", "Sesame", "Sunny", "Snowball", "Oreo" };
        public static readonly string[] Breeds = { "White cat", "Brown cat", "Black cat", "Golden retriever", "Samoyed", "Border collie" };
        internal static readonly Dictionary<string, CustomPet> Custom = new Dictionary<string, CustomPet>();
        public static IEnumerable<string> IDs
        {
            get
            {
                foreach (string id in Originals) yield return id;
                List<string> ids = new List<string>(Custom.Keys);
                ids.Sort(delegate(string a,string b) {
                    int names=StringComparer.CurrentCultureIgnoreCase.Compare(Custom[a].name,Custom[b].name);
                    return names==0 ? StringComparer.Ordinal.Compare(a,b) : names;
                });
                foreach (string id in ids) yield return id;
            }
        }
        public static bool Valid(string id) { return id != null && (Array.IndexOf(Originals, id) >= 0 || Custom.ContainsKey(id)); }
        public static bool Cat(string id)
        {
            int i = Array.IndexOf(Originals, id);
            if (i >= 0) return i < 3;
            CustomPet pet; return id != null && Custom.TryGetValue(id, out pet) && pet.species == "cat";
        }
        public static string Name(string id)
        {
            int i = Array.IndexOf(Originals, id);
            if (i >= 0) return Names[i];
            CustomPet pet; return id != null && Custom.TryGetValue(id, out pet) ? pet.name : "Pet";
        }
        public static string Breed(string id)
        {
            int i = Array.IndexOf(Originals, id);
            return i >= 0 ? Breeds[i] : Cat(id) ? "Custom cat" : "Custom dog";
        }
        public static double Now { get { return (DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds; } }
        public static float Clamp(float v, float lo, float hi) { return Math.Max(lo, Math.Min(hi, v)); }
        public static float Lerp(float a, float b, double t) { float p = Clamp((float)t, 0, 1); return a + (b - a) * p * p * (3 - 2 * p); }
        public static string Countdown(double seconds) { int s = Math.Max(0, (int)Math.Ceiling(seconds)); return String.Format("{0:00}:{1:00}:{2:00}", s / 3600, s / 60 % 60, s % 60); }
    }

    public sealed class CustomPet
    {
        public string id { get; set; }
        public string name { get; set; }
        public string species { get; set; }
        internal bool Matches(string folderName)
        {
            Guid uuid;
            if (species != "cat" && species != "dog") return false;
            if (String.IsNullOrWhiteSpace(name) || folderName != id || !id.StartsWith(species + "-", StringComparison.Ordinal)) return false;
            return Guid.TryParseExact(id.Substring(4), "D", out uuid) && id == species + "-" + uuid.ToString("D");
        }
    }

    public sealed class SavedTransition
    {
        public string from { get; set; }
        public string to { get; set; }
        public double startedAt { get; set; }
        public bool injuryApplied { get; set; }
    }
    public sealed class SavedState
    {
        public string currentID { get; set; }
        public Dictionary<string, double> recoveryUntil { get; set; }
        public Dictionary<string, int> affinity { get; set; }
        public Dictionary<string, string> accessories { get; set; }
        public SavedTransition transition { get; set; }
        public bool keyboardEnabled { get; set; }
        public double scale { get; set; }
        public bool hasPosition { get; set; }
        public int windowX { get; set; }
        public int windowY { get; set; }
        public SavedState()
        {
            currentID = "whiteCat"; recoveryUntil = new Dictionary<string, double>();
            affinity = new Dictionary<string, int>(); accessories = new Dictionary<string, string>();
            keyboardEnabled = true; scale = 1;
        }
    }

    internal sealed class PetStore
    {
        public SavedState Data = new SavedState();
        public string Error;
        private readonly string path;
        public PetStore(string root)
        {
            path = Path.Combine(root, "Data", "windows-state.json");
            if (File.Exists(path))
            {
                try
                {
                    SavedState loaded = new JavaScriptSerializer().Deserialize<SavedState>(File.ReadAllText(path));
                    if (loaded == null || loaded.recoveryUntil == null) throw new InvalidDataException();
                    if (!Pets.Valid(loaded.currentID)) loaded.currentID = "whiteCat";
                    foreach (KeyValuePair<string, double> entry in loaded.recoveryUntil)
                        if (Double.IsNaN(entry.Value) || Double.IsInfinity(entry.Value)) throw new InvalidDataException();
                    if (loaded.transition != null && (!Pets.Valid(loaded.transition.from) || !Pets.Valid(loaded.transition.to)
                        || Double.IsNaN(loaded.transition.startedAt) || Double.IsInfinity(loaded.transition.startedAt))) loaded.transition = null;
                    if (Double.IsNaN(loaded.scale) || Double.IsInfinity(loaded.scale)) loaded.scale = 1;
                    loaded.scale = Math.Max(0.65, Math.Min(1.4, loaded.scale));
                    if (loaded.affinity == null) loaded.affinity = new Dictionary<string, int>();
                    if (loaded.accessories == null) loaded.accessories = new Dictionary<string, string>();
                    Data = loaded;
                }
                catch { Error = "Saved Windows pet data could not be read. Starting with Mochi."; }
            }
            Update(Pets.Now);
        }
        public double Remaining(string id, double now)
        {
            double until; return Data.recoveryUntil.TryGetValue(id, out until) ? Math.Max(0, until - now) : 0;
        }
        public int Affinity(string id)
        {
            int points;
            return Data.affinity.TryGetValue(id, out points) ? Math.Max(0, Math.Min(100, points)) : 0;
        }
        public string Accessory(string id)
        {
            string item;
            if (Affinity(id) == 100 && Data.accessories.TryGetValue(id, out item) && (item == "bow" || item == "tie")) return item;
            return "none";
        }
        public void SetAccessory(string id, string item)
        {
            if (!Pets.Valid(id) || (item != "none" && (Affinity(id) != 100 || (item != "bow" && item != "tie")))) return;
            if (item == Accessory(id)) return;
            Data.accessories[id] = item; Save();
        }
        public string Select(string id, double now)
        {
            bool changed = Advance(now);
            try
            {
                if (!Pets.Valid(id)) return "Choose a pet from the clubhouse.";
                if (Data.transition != null) return "One moment, the handoff is still happening.";
                if (Data.currentID == id) return Pets.Name(id) + " is already here with you.";
                Data.transition = new SavedTransition { from = Data.currentID, to = id, startedAt = now };
                changed = true;
                return Pets.Cat(Data.currentID) == Pets.Cat(id) ? "A little paw bump. Your next companion is arriving." : "A playful swat, a little bandage, and a new shift.";
            }
            finally { if (changed) Save(); }
        }
        public bool Pat(string id, double now, double maximumDeadline = Double.MaxValue)
        {
            bool changed = Advance(now);
            try
            {
                if (!Pets.Valid(id)) return false;
                int affinity = Affinity(id);
                if (affinity < 100)
                {
                    Data.affinity[id] = Math.Min(100, affinity + 5);
                    changed = true;
                }
                double deadline;
                if (!Data.recoveryUntil.TryGetValue(id, out deadline) || deadline <= now || deadline > maximumDeadline) return false;
                double reduced = deadline - 300;
                if (reduced <= now) Data.recoveryUntil.Remove(id); else Data.recoveryUntil[id] = reduced;
                changed = true; return true;
            }
            finally { if (changed) Save(); }
        }
        public bool Update(double now)
        {
            bool changed = Advance(now);
            if (changed) Save();
            return changed;
        }
        private bool Advance(double now)
        {
            bool changed = false;
            SavedTransition tr = Data.transition;
            if (tr != null)
            {
                double t = Math.Max(0, now - tr.startedAt);
                if (Pets.Cat(tr.from) != Pets.Cat(tr.to) && !tr.injuryApplied && t >= 2)
                {
                    string cat = Pets.Cat(tr.from) ? tr.from : tr.to;
                    double impact = tr.startedAt + 2, deadline;
                    Data.recoveryUntil[cat] = Data.recoveryUntil.TryGetValue(cat, out deadline) && deadline > impact
                        ? deadline - 300 : impact + 10800;
                    Data.currentID = Pets.Cat(tr.from) ? tr.to : tr.from;
                    tr.injuryApplied = true; changed = true;
                }
                if (t >= 5) { Data.currentID = tr.to; Data.transition = null; changed = true; }
            }
            List<string> healed = null;
            foreach (KeyValuePair<string, double> entry in Data.recoveryUntil)
            {
                if (entry.Value > now) continue;
                if (healed == null) healed = new List<string>();
                healed.Add(entry.Key);
            }
            if (healed != null)
            {
                foreach (string id in healed) Data.recoveryUntil.Remove(id);
                changed = true;
            }
            return changed;
        }
        public void Save()
        {
            string temp = null;
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(path));
                temp = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
                File.WriteAllText(temp, new JavaScriptSerializer().Serialize(Data), new UTF8Encoding(false));
                if (!Native.MoveFileEx(temp, path, 0x1 | 0x8)) throw new Win32Exception(Marshal.GetLastWin32Error());
                Error = null;
            }
            catch { Error = "Cannot save. Keep the portable drive connected and writable. Changes stay in memory for now."; }
            finally { if (temp != null) { try { if (File.Exists(temp)) File.Delete(temp); } catch { } } }
        }
    }

    internal static class Native
    {
        [StructLayout(LayoutKind.Sequential)] public struct POINT { public int x, y; public POINT(int px, int py) { x = px; y = py; } }
        [StructLayout(LayoutKind.Sequential)] public struct SIZE { public int cx, cy; public SIZE(int w, int h) { cx = w; cy = h; } }
        [StructLayout(LayoutKind.Sequential, Pack = 1)] public struct BLENDFUNCTION { public byte BlendOp, BlendFlags, SourceConstantAlpha, AlphaFormat; }
        [StructLayout(LayoutKind.Sequential)] public struct BitmapInfoHeader
        {
            public uint headerSize;
            public int width, height;
            public ushort planes, bitCount;
            public uint compression, imageSize;
            public int xPixelsPerMeter, yPixelsPerMeter;
            public uint colorsUsed, colorsImportant;
        }
        [DllImport("gdi32.dll", SetLastError = true)] public static extern IntPtr CreateDIBSection(IntPtr dc, ref BitmapInfoHeader info, uint usage, out IntPtr bits, IntPtr section, uint offset);
        [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int key);
        [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT point);
        [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleDC(IntPtr dc);
        [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr dc);
        [DllImport("gdi32.dll")] public static extern IntPtr SelectObject(IntPtr dc, IntPtr obj);
        [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr obj);
        [DllImport("user32.dll", SetLastError = true)] public static extern bool UpdateLayeredWindow(IntPtr window, IntPtr dstDC, ref POINT dst, ref SIZE size, IntPtr srcDC, ref POINT src, int colorKey, ref BLENDFUNCTION blend, int flags);
        [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr icon);
        [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool MoveFileEx(string existing, string destination, int flags);
    }

    // The only raster used by a generated character is a new map of flat ink
    // colors, reconstructed from a coarse grid. No original photograph is drawn.
    internal sealed class DoodleCoat : IDisposable
    {
        public Color Fur, Left, Right, Muzzle, Ink, Iris;
        public readonly float[] Forehead = new float[5];
        public float HeadWidth, HeadHeight, LeftEar, RightEar, EarTilt;
        public Bitmap Markings;
        private const int Columns = 9, Rows = 7;

        internal static Color Mix(Color first, Color second, float weight)
        {
            return Color.FromArgb((int)(first.R + (second.R - first.R) * weight),
                (int)(first.G + (second.G - first.G) * weight), (int)(first.B + (second.B - first.B) * weight));
        }
        private static int Distance(Color a, Color b)
        {
            int r = a.R - b.R, g = a.G - b.G, blue = a.B - b.B;
            return r*r + g*g + blue*blue;
        }
        private static int Nearest(Color sample, Color[] palette)
        {
            int found = 0;
            for (int i = 1; i < palette.Length; i++)
                if (Distance(sample,palette[i]) < Distance(sample,palette[found])) found = i;
            return found;
        }
        private static Color Sample(Bitmap source, double x, double y)
        {
            int r = 0, g = 0, b = 0, count = 0;
            for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++)
            {
                int px = (int)Pets.Clamp((float)((x + dx * .012) * source.Width),0,source.Width-1);
                int py = (int)Pets.Clamp((float)((y + dy * .012) * source.Height),0,source.Height-1);
                Color c = source.GetPixel(px,py);
                if (c.A < 64) continue;
                r += c.R; g += c.G; b += c.B; count++;
            }
            return count == 0 ? Color.FromArgb(243,237,230) : Color.FromArgb(r/count,g/count,b/count);
        }
        // Find a central connected silhouette on a coarse grid. Four corner colors
        // provide the background estimate for photos with a reasonably plain backdrop.
        private sealed class Outline
        {
            public double X=.08, Y=.09, Width=.84, Height=.82;
            public float FaceWidth=1, FaceHeight=1, LeftEar=.5f, RightEar=.5f, Tilt;
            private List<int> region;
            private const int w=51,h=41;
            public Outline(Bitmap photo)
            {
                bool[] foreground=new bool[w*h], visited=new bool[w*h];
                var corners=new Color[] { Sample(photo,.03,.03),Sample(photo,.97,.03),Sample(photo,.03,.97),Sample(photo,.97,.97) };
                for (int y=0;y<h;y++) for (int x=0;x<w;x++)
                {
                    Color c=Sample(photo,(x+.5)/w,(y+.5)/h);
                    foreground[y*w+x]=Distance(c,corners[Nearest(c,corners)])>1500;
                }
                List<int> best=null; int bestScore=0;
                for (int start=0;start<foreground.Length;start++)
                {
                    if (!foreground[start]||visited[start]) continue;
                    var group=new List<int> { start }; visited[start]=true;
                    int score=0;
                    for (int i=0;i<group.Count;i++)
                    {
                        int pos=group[i], x=pos%w,y=pos/w;
                        score+=x>w/4&&x<3*w/4&&y>h/4&&y<3*h/4 ? 5 : 1;
                        if (x>0) Visit(pos-1,foreground,visited,group);
                        if (x+1<w) Visit(pos+1,foreground,visited,group);
                        if (y>0) Visit(pos-w,foreground,visited,group);
                        if (y+1<h) Visit(pos+w,foreground,visited,group);
                    }
                    if (score>bestScore) { best=group; bestScore=score; }
                }
                if (best==null || best.Count<90 || best.Count>w*h*.88) return;
                int left=w,right=0,top=h,bottom=0;
                foreach(int pos in best)
                {
                    int x=pos%w,y=pos/w; left=Math.Min(left,x); right=Math.Max(right,x); top=Math.Min(top,y); bottom=Math.Max(bottom,y);
                }
                int width=right-left+1,height=bottom-top+1;
                if(width<12||height<12) return;
                region=best;
                int leftTip=bottom,rightTip=bottom,crown=bottom;
                int leftTipX=left,rightTipX=right,cheekLeft=right,cheekRight=left;
                foreach(int pos in best)
                {
                    int x=pos%w,y=pos/w;
                    float u=(x-left)/(float)width,v=(y-top)/(float)height;
                    if (u>.06 && u<.39 && y<leftTip) {leftTip=y;leftTipX=x;}
                    if (u>.61 && u<.94 && y<rightTip) {rightTip=y;rightTipX=x;}
                    if (u>.42 && u<.58) crown=Math.Min(crown,y);
                    if (v>.5 && v<.71) {cheekLeft=Math.Min(cheekLeft,x);cheekRight=Math.Max(cheekRight,x);}
                }
                LeftEar=Pets.Clamp(.48f+(crown-leftTip)/(float)height*2.8f,0,1);
                RightEar=Pets.Clamp(.48f+(crown-rightTip)/(float)height*2.8f,0,1);
                Tilt=Pets.Clamp(((leftTipX+rightTipX)/2f-(left+right)/2f)/width*30,-8,8);
                float ratio=(width/(float)w*photo.Width)/(height/(float)h*photo.Height);
                float cheek=Pets.Clamp((cheekRight-cheekLeft)/(float)width,.55f,1);
                FaceWidth=Pets.Clamp(.86f + ratio*.09f + cheek*.10f,.91f,1.12f);
                FaceHeight=Pets.Clamp(1.14f-ratio*.11f,.91f,1.10f);
                X=left/(double)w; Width=width/(double)w;
                Y=top/(double)h; Height=height/(double)h;
            }
            public Color SampleFur(Bitmap photo, double x, double y)
            {
                if (region == null) return Sample(photo, x, y);
                double px = x*w-.5, py = y*h-.5, distance = Double.MaxValue;
                int nearest = 0;
                foreach (int index in region)
                {
                    double dx = px-index%w, dy = py-index/w;
                    double d = dx*dx+dy*dy;
                    if (d < distance) { distance = d; nearest = index; }
                }
                return Sample(photo, ((nearest%w)+.5)/w, ((nearest/w)+.5)/h);
            }
            private static void Visit(int i,bool[] fg,bool[] seen,List<int> group)
            {
                if (fg[i]&&!seen[i]) { seen[i]=true; group.Add(i); }
            }
        }
        public static DoodleCoat FromPhoto(Bitmap source)
        {
            Outline shape = new Outline(source);
            Color[,] cells = new Color[Columns, Rows];
            List<Color> samples = new List<Color>();
            for (int y=0; y<Rows; y++) for (int x=0; x<Columns; x++)
            {
                // Pull top and bottom corner samples inward to follow a face oval.
                double yn = y / (Rows-1.0);
                double xn = .5 + (x / (Columns-1.0) - .5) * (.74 - .23*Math.Abs(yn*2-1));
                cells[x,y] = shape.SampleFur(source,shape.X+shape.Width*xn,shape.Y+shape.Height*(.19+.65*yn));
                samples.Add(cells[x,y]);
            }
            samples.Sort(delegate(Color a, Color b) { return (2*a.R+4*a.G+a.B).CompareTo(2*b.R+4*b.G+b.B); });
            Color[] palette = { samples[3], samples[22], samples[41], samples[59] };
            for (int pass=0; pass<6; pass++)
            {
                int[,] sums = new int[4,4];
                foreach (Color sample in samples)
                {
                    int i=Nearest(sample,palette);
                    sums[i,0]+=sample.R; sums[i,1]+=sample.G; sums[i,2]+=sample.B; sums[i,3]++;
                }
                for (int i=0; i<4; i++) if (sums[i,3]>0)
                    palette[i] = Color.FromArgb(sums[i,0]/sums[i,3],sums[i,1]/sums[i,3],sums[i,2]/sums[i,3]);
            }
            Color[] inks = new Color[4]; int[] counts = new int[4];
            for (int i=0; i<4; i++)
            {
                inks[i] = Mix(palette[i],Color.FromArgb(250,231,224),.10f);
                for (int j=0; j<i; j++) if (Distance(palette[i],palette[j]) < 650) { inks[i]=inks[j]; break; }
            }
            foreach (Color sample in samples) counts[Nearest(sample,palette)]++;
            int dominant=0;
            for (int i=1; i<4; i++) if (counts[i]>counts[dominant]) dominant=i;
            DoodleCoat coat = new DoodleCoat();
            coat.Fur=inks[dominant]; coat.Left=inks[Nearest(cells[1,2],palette)]; coat.Right=inks[Nearest(cells[7,2],palette)];
            coat.Muzzle=Mix(inks[Nearest(cells[4,5],palette)],Color.FromArgb(255,248,230),.26f);
            coat.Ink=Mix(coat.Fur,Color.FromArgb(57,46,61),.73f);
            coat.LeftEar=shape.LeftEar; coat.RightEar=shape.RightEar; coat.EarTilt=shape.Tilt;
            coat.HeadWidth=shape.FaceWidth; coat.HeadHeight=shape.FaceHeight;
            // A ridge must be darker than *both* flanks at several heights to
            // become a pencil stripe. A single light/dark coat boundary is not one.
            for (int band=0;band<coat.Forehead.Length;band++)
            {
                double score=0;
                for (int row=0;row<5;row++)
                {
                    double y=shape.Y+shape.Height*(.14+row*.034);
                    double x=shape.X+shape.Width*(.3+band*.09+(row-2)*(band-2)*.003);
                    Color mid=Sample(source,x,y);
                    Color l=Sample(source,x-shape.Width*.025,y),r=Sample(source,x+shape.Width*.025,y);
                    double light=Math.Min(l.GetBrightness(),r.GetBrightness())-mid.GetBrightness();
                    score+=Math.Max(0,light-.018);
                }
                coat.Forehead[band]=Pets.Clamp((float)(score*4),0,1);
            }
            Color eyeSample=Sample(source,shape.X+shape.Width*.34,shape.Y+shape.Height*.45);
            coat.Iris=Mix(eyeSample,Color.FromArgb(146,155,129),.45f);
            const int width = 180, height = 146;
            coat.Markings = new Bitmap(width,height,PixelFormat.Format32bppArgb);
            for (int y=0; y<height; y++) for (int x=0; x<width; x++)
            {
                float gx=Pets.Clamp((x+.5f)*(Columns-1)/width+(float)Math.Sin(y*.067)*.10f,0,Columns-1);
                float gy=Pets.Clamp((y+.5f)*(Rows-1)/height+(float)Math.Sin(x*.085+.8)*.09f,0,Rows-1);
                int ix=Math.Min((int)gx,Columns-2), iy=Math.Min((int)gy,Rows-2);
                Color top=Mix(cells[ix,iy],cells[ix+1,iy],gx-ix);
                Color bottom=Mix(cells[ix,iy+1],cells[ix+1,iy+1],gx-ix);
                coat.Markings.SetPixel(x,y,inks[Nearest(Mix(top,bottom,gy-iy),palette)]);
            }
            return coat;
        }
        public void Dispose() { if (Markings != null) Markings.Dispose(); }
    }

    internal sealed class Artwork : IDisposable
    {
        private readonly Dictionary<string, Bitmap> images = new Dictionary<string, Bitmap>();
        private readonly Dictionary<string, Bitmap> desktopImages = new Dictionary<string, Bitmap>();
        private readonly Queue<string> desktopImageOrder = new Queue<string>();
        private Size desktopImageSize;
        private readonly Dictionary<string, DoodleCoat> coats = new Dictionary<string, DoodleCoat>();
        private readonly string portraitDirectory;
        public string LoadError;
        public Artwork(string root)
        {
            portraitDirectory = Path.Combine(root, "Data", "CustomPets");
            string[] poses = { "idle", "happy", "injured", "injuredHappy", "tap0", "tap1", "injuredTap0", "injuredTap1", "greet", "swat", "injuredGreet", "injuredSwat" };
            foreach (string id in Pets.Originals) foreach (string pose in poses)
            {
                string path = Path.Combine(root, "Windows", "Assets", id + "-" + pose + ".png");
                using (Image source = Image.FromFile(path)) images[id + "-" + pose] = new Bitmap(source);
            }
            Pets.Custom.Clear();
            if (Directory.Exists(portraitDirectory))
            {
                string[] folders;
                try { folders=Directory.GetDirectories(portraitDirectory); }
                catch (Exception ex)
                {
                    if (!IsPhotoError(ex)) throw;
                    folders=new string[0]; LoadError="The custom pet folder could not be opened.";
                }
                foreach (string folder in folders)
                {
                    string id = Path.GetFileName(folder);
                    if (!id.StartsWith("cat-", StringComparison.Ordinal) && !id.StartsWith("dog-", StringComparison.Ordinal)) continue;
                    try
                    {
                        CustomPet record = new JavaScriptSerializer().Deserialize<CustomPet>(File.ReadAllText(Path.Combine(folder, "pet.json")));
                        if (record == null || !record.Matches(id)) throw new InvalidDataException();
                        using (Bitmap source = ReadPortrait(Path.Combine(folder, "portrait.png")))
                            coats.Add(id, DoodleCoat.FromPhoto(source));
                        Pets.Custom.Add(id, record);
                    }
                    catch (Exception ex)
                    {
                        if (!IsPhotoError(ex) && !(ex is InvalidOperationException)) throw;
                        LoadError = "A custom pet could not be opened. Check its pet.json and portrait.png in Data/CustomPets.";
                    }
                }
            }
            MigrateLegacy(root);
        }
        internal static bool IsPhotoError(Exception ex)
        {
            return ex is ArgumentException || ex is IOException || ex is InvalidDataException ||
                ex is UnauthorizedAccessException || ex is ExternalException || ex is OutOfMemoryException;
        }
        private static Bitmap ReadPortrait(string file)
        {
            using (FileStream stream = File.OpenRead(file))
            {
                if (stream.Length > 32L * 1024 * 1024) throw new InvalidDataException("Choose an image smaller than 32 MB.");
                using (Image source = Image.FromStream(stream, true, false))
                {
                    if (source.RawFormat.Guid != ImageFormat.Jpeg.Guid && source.RawFormat.Guid != ImageFormat.Png.Guid)
                        throw new InvalidDataException("Choose a JPEG or PNG image.");
                    if ((long)source.Width * source.Height > 64000000)
                        throw new InvalidDataException("Choose a photo of 64 megapixels or less.");
                    if (Array.IndexOf(source.PropertyIdList, 0x0112) >= 0)
                    {
                        byte[] orientation = source.GetPropertyItem(0x0112).Value;
                        if (orientation.Length >= 2)
                        {
                            RotateFlipType[] rotations = { RotateFlipType.RotateNoneFlipNone, RotateFlipType.RotateNoneFlipX,
                                RotateFlipType.Rotate180FlipNone, RotateFlipType.Rotate180FlipX, RotateFlipType.Rotate90FlipX,
                                RotateFlipType.Rotate90FlipNone, RotateFlipType.Rotate270FlipX, RotateFlipType.Rotate270FlipNone };
                            int value = BitConverter.ToUInt16(orientation, 0);
                            if (value > 1 && value <= 8) source.RotateFlip(rotations[value - 1]);
                        }
                    }
                    Bitmap normalized = new Bitmap(600, 480, PixelFormat.Format32bppArgb);
                    try
                    {
                        float scale = Math.Max(600f / source.Width, 480f / source.Height);
                        float cropWidth = 600f / scale, cropHeight = 480f / scale;
                        using (Graphics g = Graphics.FromImage(normalized))
                        {
                            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                            g.DrawImage(source, new RectangleF(0, 0, 600, 480),
                                new RectangleF((source.Width - cropWidth) / 2, (source.Height - cropHeight) / 2, cropWidth, cropHeight), GraphicsUnit.Pixel);
                        }
                        return normalized;
                    }
                    catch { normalized.Dispose(); throw; }
                }
            }
        }
        private void WriteCompanion(CustomPet record, string file)
        {
            if (!record.Matches(record.id)) throw new ArgumentException("Choose a name and species.");
            Directory.CreateDirectory(portraitDirectory);
            string stage = Path.Combine(portraitDirectory, ".creating-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(stage);
            DoodleCoat coat = null;
            try
            {
                using (Bitmap source = ReadPortrait(file))
                {
                    coat = DoodleCoat.FromPhoto(source);
                    source.Save(Path.Combine(stage, "portrait.png"), ImageFormat.Png);
                }
                File.WriteAllText(Path.Combine(stage, "pet.json"), new JavaScriptSerializer().Serialize(record), new UTF8Encoding(false));
                Directory.Move(stage, Path.Combine(portraitDirectory, record.id));
                coats.Add(record.id, coat); coat = null;
                Pets.Custom.Add(record.id, record);
            }
            finally
            {
                if (coat != null) coat.Dispose();
                if (Directory.Exists(stage)) Directory.Delete(stage, true);
            }
        }
        private void MigrateLegacy(string root)
        {
            for (int index = 0; index < Pets.Originals.Length; index++)
            {
                string original = Pets.Originals[index], species = Pets.Cat(original) ? "cat" : "dog";
                string legacy = Path.Combine(root, "Data", "Portraits", original + ".png");
                string id = species + "-00000000-0000-4000-8000-00000000000" + (index + 1);
                if (!File.Exists(legacy) || Directory.Exists(Path.Combine(portraitDirectory, id))) continue;
                try { WriteCompanion(new CustomPet { id = id, name = Pets.Name(original) + " Junior", species = species }, legacy); }
                catch (Exception ex)
                {
                    if (!IsPhotoError(ex)) throw;
                    LoadError = "An older pet photo could not be converted. Its original file is still on the drive.";
                }
            }
        }
        public string CreateCompanion(string name, string species, string file)
        {
            CustomPet record = new CustomPet { id = species + "-" + Guid.NewGuid().ToString("D"), name = name.Trim(), species = species };
            WriteCompanion(record, file); return record.id;
        }
        private void ClearDesktopImages()
        {
            foreach (Bitmap image in desktopImages.Values) image.Dispose();
            desktopImages.Clear(); desktopImageOrder.Clear();
        }
        private Bitmap DesktopImage(string poseKey, float scale, bool mirror)
        {
            Size size = new Size((int)Math.Round(240 * scale), (int)Math.Round(250 * scale));
            if (size != desktopImageSize) { ClearDesktopImages(); desktopImageSize = size; }
            Bitmap image;
            string key = mirror ? poseKey + "-mirror" : poseKey;
            if (desktopImages.TryGetValue(key, out image)) return image;

            image = new Bitmap(size.Width, size.Height, PixelFormat.Format32bppPArgb);
            try
            {
                using (Graphics g = Graphics.FromImage(image))
                {
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.DrawImage(images[poseKey], new Rectangle(Point.Empty, size));
                }
                if (mirror) image.RotateFlip(RotateFlipType.RotateNoneFlipX);
            }
            catch { image.Dispose(); throw; }
            // Keep recent poses for the two actors in a handoff, even on a small portable system.
            if (desktopImages.Count == 12)
            {
                string oldest = desktopImageOrder.Dequeue();
                desktopImages[oldest].Dispose(); desktopImages.Remove(oldest);
            }
            desktopImageOrder.Enqueue(key); desktopImages.Add(key, image);
            return image;
        }
        public void Draw(Graphics g, string id, string pose, RectangleF bounds, bool mirror, float gazeX, float gazeY, string accessory, float desktopScale = 0)
        {
            GraphicsState state = g.Save();
            DoodleCoat coat;
            bool generated = coats.TryGetValue(id, out coat);
            if (!generated && desktopScale > 0)
            {
                Bitmap sprite = DesktopImage(id + "-" + pose, desktopScale, mirror);
                GraphicsState device = g.Save();
                g.ResetTransform();
                g.DrawImageUnscaled(sprite, (int)Math.Round(bounds.X * desktopScale), (int)Math.Round(bounds.Y * desktopScale));
                g.Restore(device);
            }
            g.TranslateTransform(mirror ? bounds.Right : bounds.Left, bounds.Top);
            g.ScaleTransform((mirror ? -1 : 1) * bounds.Width / 240f, bounds.Height / 250f);
            bool happy = pose == "happy" || pose == "injuredHappy";
            bool blink = generated && Pets.Now % 5.1 > 4.97;
            if (generated)
            {
                DrawBody(g, coat, Pets.Cat(id), pose);
                DrawFace(g, coat, Pets.Cat(id), happy || blink, pose.StartsWith("injured", StringComparison.Ordinal));
            }
            else if (desktopScale == 0) g.DrawImage(images[id + "-" + pose], new RectangleF(0, 0, 240, 250));
            if (!happy && !blink)
            {
                float dx = Pets.Clamp(gazeX, -1, 1) * 4.5f * (mirror ? -1 : 1), dy = Pets.Clamp(gazeY, -1, 1) * 3.5f;
                using (Brush pupil = new SolidBrush(id == "blackCat" ? Color.FromArgb(23, 23, 32) : Color.FromArgb(51, 49, 59)))
                {
                    g.FillEllipse(pupil, 83 + dx, 98.5f + dy, 8, 15);
                    g.FillEllipse(pupil, 149 + dx, 98.5f + dy, 8, 13.5f);
                }
                g.FillEllipse(Brushes.White, 85 + dx, 101 + dy, 2, 2.5f);
                g.FillEllipse(Brushes.White, 151 + dx, 101 + dy, 2, 2.5f);
            }
            DrawAccessory(g, accessory);
            if (generated) DrawKeyboardAndPaws(g, coat, pose);
            g.Restore(state);
        }
        private static void FillOval(Graphics g, Pen pen, Color color, float x, float y, float w, float h)
        {
            using (Brush fill = new SolidBrush(color)) g.FillEllipse(fill,x,y,w,h);
            if (pen != null) g.DrawEllipse(pen,x,y,w,h);
        }
        private static void DrawBody(Graphics g, DoodleCoat coat, bool cat, string pose)
        {
            bool happy = pose == "happy" || pose == "injuredHappy";
            float wag = (float)Math.Sin(Pets.Now*(cat ? 2 : 4))*5;
            using (Pen ink = new Pen(coat.Ink,2.1f))
            using (Pen tail = new Pen(coat.Right,cat ? 9 : 14))
            using (Pen tailOutline = new Pen(coat.Ink,tail.Width+3))
            using (GraphicsPath tailLine = new GraphicsPath())
            {
                tail.StartCap = tail.EndCap = tailOutline.StartCap = tailOutline.EndCap = LineCap.Round;
                tailLine.AddBezier(155,210, 193,223, 215+wag,196, 206+wag,174);
                if (cat) tailLine.AddBezier(206+wag,174, 201+wag,156, 186,161, 187,176);
                g.DrawPath(tailOutline,tailLine); g.DrawPath(tail,tailLine);
                FillOval(g,ink,coat.Fur,73,137,96,89);
                FillOval(g,null,coat.Muzzle,96,146,54,70);
                FillOval(g,ink,coat.Left,63,204,38,18);
                FillOval(g,ink,coat.Right,141,204,38,18);
                using (Pen pencil=new Pen(Color.FromArgb(126,coat.Ink),1.2f))
                {
                    g.DrawLines(pencil,new Point[]{new Point(77,180),new Point(74,186),new Point(80,182)});
                    g.DrawLines(pencil,new Point[]{new Point(152,191),new Point(157,185),new Point(155,193)});
                    g.DrawBezier(pencil,75,231,96,233,148,230,171,232);
                }
                using (Pen collar=new Pen(Color.FromArgb(166,144,186),5))
                    g.DrawBezier(collar,89,154,105,163,136,166,152,153);
                FillOval(g,ink,Color.FromArgb(230,195,128),116,158,8,8);
                for (int side=0;side<2;side++)
                {
                    float reach=side==0?coat.LeftEar:coat.RightEar;
                    GraphicsState ear=g.Save();
                    if (side==1) { g.TranslateTransform(240,2); g.ScaleTransform(-1,1); }
                    using (GraphicsPath shape = new GraphicsPath())
                    {
                        if (cat || reach>.54f)
                        {
                            float tip=cat ? 34-20*reach : 42-13*reach;
                            shape.AddBezier(56,85, 50,64, 51,tip+1, 55+coat.EarTilt,tip);
                            shape.AddBezier(55+coat.EarTilt,tip, 65,tip-3, 90,43, 99,68);
                            shape.CloseFigure();
                        }
                        else
                        {
                            shape.AddBezier(75,66,48,52,37,66,35,91);
                            shape.AddBezier(35,91,25,131,36,153,48,149);
                            shape.AddBezier(48,149,67,149,76,96,75,66); shape.CloseFigure();
                        }
                        using (Brush earColor=new SolidBrush(side==0?coat.Left:coat.Right)) g.FillPath(earColor,shape);
                        g.DrawPath(ink,shape);
                        using (Pen hair=new Pen(DoodleCoat.Mix(coat.Ink,Color.FromArgb(215,153,157),.6f),2))
                            if (cat || reach>.54f) g.DrawBezier(hair,62,69,60,60,61,46,65,43);
                            else g.DrawBezier(hair,47,83,43,92,39,113,42,124);
                    }
                    g.Restore(ear);
                }
                // A little hand-inked cowlick above the face silhouette.
                g.DrawLines(ink,new Point[]{ new Point(109,53),new Point(105,41),new Point(119,50),new Point(124,39),new Point(128,52) });
                if (happy)
                {
                    using (Brush blush=new SolidBrush(Color.FromArgb(217,146,166)))
                    using (Font font=new Font("Segoe UI Symbol",16,FontStyle.Bold,GraphicsUnit.Pixel))
                        g.DrawString("\u2665",font,blush,190,58);
                }
            }
        }
        private static void DrawMuzzle(Graphics g, DoodleCoat coat, bool cat, bool happy)
        {
            using (Pen ink=new Pen(coat.Ink,2f))
            using (Pen blush=new Pen(Color.FromArgb(happy?196:120,211,130,147),2f))
            {
                ink.StartCap=ink.EndCap=LineCap.Round;
                FillOval(g,null,coat.Muzzle,cat?101:94,117,cat?40:53,27);
                FillOval(g,ink,cat?Color.FromArgb(187,135,141):coat.Ink,114,119,13,8);
                g.DrawBezier(ink,120,127,118,137,111,139,108,132);
                g.DrawBezier(ink,120,127,124,137,132,138,134,130);
                if (cat)
                {
                    g.DrawLine(ink,76,132,46,126); g.DrawLine(ink,78,137,46,141);
                    g.DrawLine(ink,162,132,193,126); g.DrawLine(ink,162,137,193,141);
                }
                for (int x=0;x<3;x++)
                {
                    g.DrawLine(blush,66+x*5,127,69+x*5,121);
                    g.DrawLine(blush,161+x*5,127,164+x*5,121);
                }
            }
        }
        private static void DrawKeyboardAndPaws(Graphics g, DoodleCoat coat, string pose)
        {
            using (Pen ink = new Pen(coat.Ink,1.7f))
            using (GraphicsPath board=PetWindow.Rounded(new RectangleF(53,198,134,28),6))
            using (Brush baseColor=new SolidBrush(Color.FromArgb(209,192,216)))
            using (Pen key=new Pen(Color.FromArgb(141,121,155),.8f))
            {
                g.FillPath(baseColor,board); g.DrawPath(ink,board);
                for (int r=0;r<2;r++) for (int c=0;c<9;c++)
                {
                    float x=60+c*13.5f+r*2,y=202+r*9;
                    g.FillRectangle(Brushes.LavenderBlush,x,y,10,6); g.DrawRectangle(key,x,y,10,6);
                }
                for (int side=0;side<2;side++)
                {
                    bool right=side==1;
                    bool greet=right && pose.EndsWith("greet",StringComparison.OrdinalIgnoreCase);
                    bool swat=right && pose.EndsWith("swat",StringComparison.OrdinalIgnoreCase);
                    float x=right?143:78, y=196;
                    bool active=pose.EndsWith("0",StringComparison.Ordinal)||pose.EndsWith("1",StringComparison.Ordinal);
                    if (active) y += right == pose.EndsWith("1",StringComparison.Ordinal) ? -6 : 4;
                    float reach=greet?30:swat?46:0;
                    x+=reach; y-=greet?39:swat?49:0;
                    using (GraphicsPath arm=new GraphicsPath())
                    {
                        float shoulder=right?143:90;
                        arm.AddBezier(shoulder,168,shoulder+12,164,x+20,y-14,x+20,y);
                        arm.AddBezier(x+20,y,x+21,y+12,x-1,y+12,x-4,y+3);
                        arm.AddBezier(x-4,y+3,x-5,y-7,shoulder-6,180,shoulder,168); arm.CloseFigure();
                        using (Brush sleeve=new SolidBrush(right?coat.Right:coat.Left)) g.FillPath(sleeve,arm);
                        g.DrawPath(ink,arm);
                    }
                    if (reach>0) FillOval(g,null,Color.FromArgb(220,166,171),x+3,y-1,10,8);
                    else { g.DrawLine(key,x+5,y+2,x+5,y+7); g.DrawLine(key,x+12,y+2,x+12,y+7); }
                }
            }
        }
        private static void DrawFace(Graphics g, DoodleCoat coat, bool cat, bool happy, bool injured)
        {
            using (GraphicsPath head = new GraphicsPath())
            using (Pen outline = new Pen(coat.Ink, 2f))
            {
                head.AddBezier(52,94, 58,63, 82,42, 118,49);
                head.AddBezier(118,49, 152,45, 185,66, 187,98);
                head.AddLine(187,98, 191,116); head.AddLine(191,116, 187,121); head.AddLine(187,121, 192,124);
                head.AddBezier(192,124, 193,135, 182,144, 168,148);
                head.AddBezier(168,148, 152,161, 141,156, 119,160);
                head.AddBezier(119,160, 97,163, 80,155, 67,143);
                head.AddLine(67,143, 48,135); head.AddLine(48,135, 53,129); head.AddLine(53,129, 46,124);
                head.AddBezier(46,124, 43,113, 48,105, 52,94);
                head.CloseFigure();
                using (Matrix shape = new Matrix())
                {
                    shape.Translate(120,105); shape.Scale(coat.HeadWidth, coat.HeadHeight); shape.Translate(-120,-105);
                    head.Transform(shape);
                }
                GraphicsState clip = g.Save();
                g.SetClip(head, CombineMode.Intersect);
                g.DrawImage(coat.Markings, head.GetBounds());
                g.Restore(clip);
                g.DrawPath(outline, head);
                using (Pen scratch=new Pen(Color.FromArgb(126,coat.Ink),1.3f))
                {
                    g.DrawLines(scratch,new Point[]{new Point(60,86),new Point(66,80),new Point(64,88),new Point(71,82)});
                    g.DrawLines(scratch,new Point[]{new Point(163,142),new Point(168,137),new Point(167,145),new Point(174,139)});
                    for (int i=0;i<coat.Forehead.Length;i++)
                    {
                        float strength=coat.Forehead[i];
                        if (strength<.13f) continue;
                        float middle=120+(i-2)*10;
                        using (Pen stripe=new Pen(Color.FromArgb((int)(110+strength*110),coat.Ink),1+strength*2.6f))
                        {
                            stripe.StartCap=stripe.EndCap=LineCap.Round;
                            g.DrawBezier(stripe,middle+(i-2)*2,53,middle+(i-2),60,middle+1,66,middle-(i-2),66+7*strength);
                        }
                    }
                    g.DrawBezier(scratch,79,84,84,81,90,81,93,83);
                    g.DrawBezier(scratch,145,84,150,82,155,82,159,85);
                }
                DrawMuzzle(g, coat, cat, happy);
                using (Brush eye = new SolidBrush(Color.FromArgb(247, 250, 244, 237)))
                {
                    foreach (int x in new int[] { 87, 153 })
                    {
                        if (happy)
                        {
                            g.FillEllipse(eye, x - 14, 94, 28, 23);
                            outline.Width = 2.7f;
                            g.DrawBezier(outline, x - 11,108, x - 6,97, x + 6,97, x + 11,108);
                        }
                        else
                        {
                            int offset = x == 87 ? 0 : 3;
                            RectangleF shape = new RectangleF(x - 13 + offset / 2f, 91 + offset / 2f, 26 - offset, 29 - offset);
                            g.FillEllipse(eye, shape); g.DrawEllipse(outline, shape.X, shape.Y, shape.Width, shape.Height);
                            FillOval(g,null,coat.Iris,x-8,96,16,21-offset);
                        }
                    }
                }
            }
            if (injured)
            {
                using (Pen red = new Pen(Color.FromArgb(207,107,114), 2))
                {
                    foreach (Point mark in new Point[] { new Point(70,72), new Point(151,69) })
                    {
                        g.DrawLine(red, mark.X, mark.Y, mark.X + 4, mark.Y + 7);
                        g.DrawLine(red, mark.X + 6, mark.Y - 2, mark.X + 9, mark.Y + 5);
                        g.DrawLine(red, mark.X, mark.Y + 5, mark.X + 8, mark.Y + 2);
                    }
                    DrawBandage(g, red, 115, 66, -12);
                    DrawBandage(g, red, 65, 132, -22);
                    DrawBandage(g, red, 171, 134, 18);
                }
            }
        }
        private static void DrawBandage(Graphics g, Pen red, float x, float y, float angle)
        {
            GraphicsState transform = g.Save();
            g.TranslateTransform(x, y); g.RotateTransform(angle);
            using (GraphicsPath strip = PetWindow.Rounded(new RectangleF(-14,-5.5f,28,11), 3))
            using (Brush plaster = new SolidBrush(Color.FromArgb(234,199,156)))
            using (Brush pad = new SolidBrush(Color.FromArgb(248,228,200)))
            using (Brush dots = new SolidBrush(Color.FromArgb(161,128,103)))
            using (Pen border = new Pen(Color.FromArgb(158,116,92), .9f))
            {
                g.DrawLine(red, -18, -1, 18, 1);
                g.FillPath(plaster, strip); g.DrawPath(border, strip);
                g.FillRectangle(pad, -5,-4.5f,10,9);
                g.FillEllipse(dots, -10,-2,1.5f,1.5f); g.FillEllipse(dots, 9,1,1.5f,1.5f);
            }
            g.Restore(transform);
        }
        private static void DrawAccessory(Graphics g, string accessory)
        {
            if (accessory == "none") return;
            using (Pen ink = new Pen(Color.FromArgb(91,68,97), 1.4f))
            {
                if (accessory == "bow")
                {
                    using (GraphicsPath ribbon = new GraphicsPath())
                    using (Brush rose = new SolidBrush(Color.FromArgb(187,130,160)))
                    using (Brush knot = new SolidBrush(Color.FromArgb(227,174,194)))
                    {
                        ribbon.AddBezier(120,164, 112,161, 102,151, 99,157);
                        ribbon.AddBezier(99,157, 96,165, 96,177, 101,175);
                        ribbon.AddBezier(101,175, 111,173, 117,167, 120,166);
                        ribbon.CloseFigure();
                        ribbon.AddBezier(120,164, 127,162, 138,151, 141,158);
                        ribbon.AddBezier(141,158, 144,166, 144,178, 138,176);
                        ribbon.AddBezier(138,176, 128,173, 123,168, 120,166);
                        ribbon.CloseFigure();
                        g.FillPath(rose,ribbon); g.DrawPath(ink,ribbon);
                        g.FillEllipse(knot,115,160,10,11); g.DrawEllipse(ink,115,160,10,11);
                    }
                }
                else if (accessory == "tie")
                {
                    Point[] blade = {new Point(118,166),new Point(124,166),new Point(129,185),new Point(120,193),new Point(113,185)};
                    Point[] knot = {new Point(113,160),new Point(127,160),new Point(123,168),new Point(117,168)};
                    using (Brush plum = new SolidBrush(Color.FromArgb(136,114,164)))
                    using (Brush lilac = new SolidBrush(Color.FromArgb(167,139,185)))
                    using (Pen stripe = new Pen(Color.FromArgb(213,196,222), 1.5f))
                    {
                        g.FillPolygon(plum, blade); g.DrawPolygon(ink, blade);
                        g.DrawLine(stripe,117,177,124,173); g.DrawLine(stripe,115,184,126,179);
                        g.FillPolygon(lilac,knot); g.DrawPolygon(ink,knot);
                    }
                }
            }
        }
        public void Dispose()
        {
            ClearDesktopImages();
            foreach (Bitmap image in images.Values) image.Dispose();
            foreach (DoodleCoat coat in coats.Values) coat.Dispose();
            images.Clear(); coats.Clear();
        }
    }

    internal sealed class CompanionContext : ApplicationContext
    {
        public readonly PetStore Store;
        public readonly Artwork Art;
        public readonly PetWindow Pet;
        public readonly HouseWindow House;
        public string Notice = "Choose a little companion for your day.";
        public bool Quitting;
        public bool Hidden;
        public double LastTap = -100, HappyUntil;
        public int TapSide;
        public double Now { get { return clock.Elapsed.TotalSeconds; } }
        private readonly Stopwatch clock = Stopwatch.StartNew();
        private readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();
        private readonly NotifyIcon tray = new NotifyIcon();
        private readonly bool[] pressed = new bool[256];
        private readonly string root;
        private string stopToken, showToken;
        private double nextHouseRefresh, nextSignalCheck, scaleSaveAt = Double.PositiveInfinity;
        private Task<string[]> signalRead;
        private double heldSince = -1, lastRepeat;
        public CompanionContext(string folder)
        {
            root = folder; Art = new Artwork(root); Store = new PetStore(root);
            stopToken = ReadSignal("stop-windows.signal"); showToken = ReadSignal("show-windows.signal");
            if (Store.Error != null || Art.LoadError != null) Notice = Store.Error ?? Art.LoadError;
            Pet = new PetWindow(this); MainForm = Pet; House = new HouseWindow(this);
            tray.Text = "PawShift - Desktop companions"; tray.Icon = SystemIcons.Application;
            tray.ContextMenuStrip = Menu(false); tray.DoubleClick += delegate { ShowHouse(); }; tray.Visible = true;
            timer.Interval = 15; timer.Tick += Tick;
            Pet.Show(); Pet.Render(); House.Show(); timer.Start();
        }
        private string ReadSignal(string name) { try { string path = Path.Combine(root, "Data", name); return File.Exists(path) ? File.ReadAllText(path) : null; } catch { return null; } }
        private void Tick(object sender, EventArgs e)
        {
            double elapsed = Now;
            bool hadTransition = Store.Data.transition != null;
            bool changed = Store.Update(Pets.Now);
            if (hadTransition && Store.Data.transition == null) Notice = Pets.Name(Store.Data.currentID) + " is here. Tap an eye for a little smile.";
            if (!Hidden)
            {
                if (Store.Data.keyboardEnabled) PollKeys();
                Pet.Render();
            }
            if (elapsed >= scaleSaveAt)
            {
                scaleSaveAt = Double.PositiveInfinity;
                Store.Save();
            }
            if (House.Visible && House.WindowState != FormWindowState.Minimized && (changed || elapsed >= nextHouseRefresh))
            {
                nextHouseRefresh = elapsed + 1;
                House.RefreshState();
            }
            CheckLauncherSignals(elapsed);
        }
        private void CheckLauncherSignals(double elapsed)
        {
            if (signalRead != null && signalRead.IsCompleted)
            {
                string[] tokens = signalRead.Result;
                signalRead = null;
                if (tokens[0] != null && tokens[0] != stopToken) { Quit(); return; }
                if (tokens[1] != null && tokens[1] != showToken) { showToken = tokens[1]; ShowHouse(); }
            }
            if (elapsed < nextSignalCheck || signalRead != null) return;
            nextSignalCheck = elapsed + 0.5;
            // A slow portable drive must not hold the UI thread between animation frames.
            signalRead = Task.Run(() => new[] { ReadSignal("stop-windows.signal"), ReadSignal("show-windows.signal") });
        }
        private void PollKeys()
        {
            bool down = false, newDown = false;
            for (int key = 8; key < 255; key++)
            {
                bool isDown = (Native.GetAsyncKeyState(key) & 0x8000) != 0;
                if (isDown && !pressed[key]) newDown = true;
                pressed[key] = isDown; down |= isDown;
            }
            if (newDown) { Tap(); heldSince = Now; lastRepeat = Now; }
            if (!down) heldSince = -1;
            else if (heldSince >= 0 && Now - heldSince > 0.38 && Now - lastRepeat > 0.09) { Tap(); lastRepeat = Now; }
        }
        public void Select(string id)
        {
            if (Hidden) ToggleHidden();
            Notice = Store.Select(id, Pets.Now);
            if (Store.Data.currentID == id && Store.Data.transition == null) PetEyes();
            House.RefreshState();
        }
        public void Tap() { LastTap = Now; TapSide = 1 - TapSide; }
        public void PetEyes() { HappyUntil = Now + 2.1; }
        public void Pat(string id, double maximumDeadline = Double.MaxValue)
        {
            int before = Store.Affinity(id);
            bool healed = Store.Pat(id, Pets.Now, maximumDeadline);
            if (before < 100 && Store.Affinity(id) == 100)
                Notice = Pets.Name(id) + " unlocked the bow and necktie!";
            else if (healed)
                Notice = Store.Remaining(id, Pets.Now) > 0 ? Pets.Name(id) + " feels better. Five minutes less to heal." : Pets.Name(id) + " is all healed!";
            House.RefreshState();
        }
        public void ShowHouse()
        {
            House.RefreshState(); House.Show();
            if (House.WindowState == FormWindowState.Minimized) House.WindowState = FormWindowState.Normal;
            House.Activate();
        }
        public void ToggleHidden()
        {
            Hidden = !Hidden;
            timer.Interval = Hidden ? 100 : 15;
            if (Hidden) { Pet.Hide(); ResetKeys(); }
            else { Pet.Show(); Pet.Render(); }
            House.RefreshState();
        }
        private void ResetKeys() { Array.Clear(pressed, 0, pressed.Length); heldSince = -1; }
        public void SetKeyboard(bool enabled) { Store.Data.keyboardEnabled = enabled; ResetKeys(); Store.Save(); }
        public void SetScale(double scale)
        {
            Store.Data.scale = Math.Max(0.65, Math.Min(1.4, scale));
            Pet.ApplyScale();
            scaleSaveAt = Now + 0.35;
        }
        public ContextMenuStrip Menu(bool pets)
        {
            ContextMenuStrip menu = new ContextMenuStrip();
            if (pets)
            {
                foreach (string id in Pets.IDs)
                {
                    menu.Items.Add(PetMenuItem(id));
                }
                menu.Items.Add(new ToolStripSeparator());
            }
            menu.Items.Add("Open pet house", null, delegate { ShowHouse(); });
            menu.Items.Add("Show / hide pet", null, delegate { ToggleHidden(); });
            menu.Items.Add("Quit PawShift", null, delegate { Quit(); });
            return menu;
        }
        public ToolStripMenuItem PetMenuItem(string id)
        {
            ToolStripMenuItem item = new ToolStripMenuItem(Pets.Name(id) + " / " + Pets.Breed(id));
            item.Click += delegate { Select(id); }; return item;
        }
        public void Quit()
        {
            if (Quitting) return;
            Pet.CommitPendingPat(); Quitting = true; timer.Stop();
            Pet.SavePosition(); tray.Visible = false; tray.Dispose();
            House.Close(); Pet.Close(); timer.Dispose(); Art.Dispose(); ExitThread();
        }
    }

    internal sealed class Actor
    {
        public string ID; public float X; public bool Mirror, Greet, Swat;
        public Actor(string id, float x) { ID = id; X = x; }
        public RectangleF Bounds { get { return new RectangleF(X, 60, 240, 250); } }
    }

    internal sealed class PetWindow : Form
    {
        private readonly CompanionContext app;
        private bool dragging, pointerDown, pressedEye, doubleBody;
        private string pressedActor, pendingPatActor;
        private double pendingPatDeadline;
        private readonly System.Windows.Forms.Timer patTimer = new System.Windows.Forms.Timer();
        private Point dragStart, windowStart;
        private readonly ContextMenuStrip petMenu;
        private FrameSurface surface;
        private string lastID, lastPose, lastAccessory;
        private float lastGazeX, lastGazeY, lastScale;
        public PetWindow(CompanionContext context)
        {
            app = context; FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; TopMost = true;
            StartPosition = FormStartPosition.Manual; Text = "PawShift companion"; petMenu = app.Menu(true);
            patTimer.Interval = Math.Max(1, SystemInformation.DoubleClickTime + 10);
            patTimer.Tick += delegate { CommitPendingPat(); };
            Size = new Size((int)(640 * app.Store.Data.scale), (int)(340 * app.Store.Data.scale));
            if (app.Store.Data.hasPosition) Location = new Point(app.Store.Data.windowX, app.Store.Data.windowY); else MoveToCorner(false);
            Constrain();
        }
        public void AddToMenu(string id)
        {
            int index=0;
            while (index<petMenu.Items.Count && !(petMenu.Items[index] is ToolStripSeparator)) index++;
            petMenu.Items.Insert(index, app.PetMenuItem(id));
        }
        protected override bool ShowWithoutActivation { get { return true; } }
        protected override CreateParams CreateParams { get { CreateParams p = base.CreateParams; p.ExStyle |= 0x80000 | 0x80 | 0x08000000; return p; } }
        protected override void WndProc(ref Message m) { if (m.Msg == 0x21) { m.Result = new IntPtr(3); return; } base.WndProc(ref m); }
        protected override void OnPaint(PaintEventArgs e) { }
        protected override void OnPaintBackground(PaintEventArgs e) { }
        public void ApplyScale()
        {
            int center = Left + Width / 2, bottom = Bottom;
            Size = new Size((int)(640 * app.Store.Data.scale), (int)(340 * app.Store.Data.scale));
            Location = new Point(center - Width / 2, bottom - Height); Constrain(); RememberPosition(); Render();
        }
        public void MoveToCorner(bool save)
        {
            Rectangle area = Screen.FromPoint(Cursor.Position).WorkingArea;
            Location = new Point(area.Right - Width - 12, area.Bottom - Height - 12);
            if (save) SavePosition();
        }
        private void Constrain()
        {
            Rectangle area = Screen.FromRectangle(Bounds).WorkingArea;
            Location = new Point(Math.Max(area.Left, Math.Min(Left, area.Right - Width)), Math.Max(area.Top, Math.Min(Top, area.Bottom - Height)));
        }
        private void RememberPosition() { app.Store.Data.windowX = Left; app.Store.Data.windowY = Top; app.Store.Data.hasPosition = true; }
        public void SavePosition() { RememberPosition(); app.Store.Save(); }
        private List<Actor> Actors(double now)
        {
            SavedTransition tr = app.Store.Data.transition;
            if (tr == null) return new List<Actor> { new Actor(app.Store.Data.currentID, 200) };
            double t = Math.Max(0, now - tr.startedAt);
            Actor outgoing = new Actor(tr.from, Pets.Lerp(200, 155, t / 1.5));
            Actor incoming = new Actor(tr.to, Pets.Lerp(660, 285, t / 1.5));
            if (Pets.Cat(tr.from) == Pets.Cat(tr.to))
            {
                outgoing.Greet = incoming.Greet = t >= 1.5 && t < 3.1; incoming.Mirror = true;
                if (t >= 3.1) { outgoing.X = Pets.Lerp(155, -270, (t - 3.1) / 1.9); incoming.X = Pets.Lerp(285, 200, (t - 3.1) / 1.9); }
            }
            else if (!Pets.Cat(tr.from))
            {
                outgoing.Swat = t >= 1.65 && t < 2.35;
                if (t >= 2 && t < 2.8) incoming.X += (float)Math.Sin(t * 55) * 3;
                if (t >= 2.8 && t < 3.7) incoming.X = Pets.Lerp(285, 660, (t - 2.8) / 0.9);
                if (t >= 3.7) incoming.X = Pets.Lerp(660, 200, (t - 3.7) / 1.3);
                if (t >= 2.8) outgoing.X = Pets.Lerp(155, -270, (t - 2.8) / 1.6);
            }
            else
            {
                incoming.Mirror = true; incoming.Swat = t >= 1.65 && t < 2.35;
                if (t >= 2 && t < 3) outgoing.X += (float)Math.Sin(t * 55) * 3;
                if (t >= 3) { outgoing.X = Pets.Lerp(155, -270, (t - 3) / 2); incoming.X = Pets.Lerp(285, 200, (t - 3) / 2); }
            }
            return new List<Actor> { outgoing, incoming };
        }
        private string Pose(bool injured, bool happy, double tapping, bool greet, bool swat)
        {
            if (happy) return injured ? "injuredHappy" : "happy";
            if (swat) return injured ? "injuredSwat" : "swat";
            if (greet) return injured ? "injuredGreet" : "greet";
            if (tapping >= 0 && tapping < 0.65)
            {
                bool right = (app.TapSide + (int)(tapping * 12)) % 2 != 0;
                if (injured) return right ? "injuredTap1" : "injuredTap0";
                return right ? "tap1" : "tap0";
            }
            return injured ? "injured" : "idle";
        }
        protected override void OnVisibleChanged(EventArgs e) { lastID = null; base.OnVisibleChanged(e); }
        protected override void OnHandleCreated(EventArgs e) { lastID = null; base.OnHandleCreated(e); }
        public void Render()
        {
            if (!IsHandleCreated || !Visible || Width <= 0 || Height <= 0) return;
            if (surface == null || surface.Size != Size)
            {
                if (surface != null) surface.Dispose();
                surface = null;
                surface = new FrameSurface(Size);
                lastID = null;
            }
            float scale = (float)app.Store.Data.scale;
            Native.POINT cursor; Native.GetCursorPos(out cursor);
            float mx = (cursor.x - Left) / scale, my = (cursor.y - Top) / scale;
            double now = Pets.Now, elapsed = app.Now;
            bool happy = elapsed < app.HappyUntil;
            double tapping = elapsed - app.LastTap;
            SavedTransition tr = app.Store.Data.transition;
            if (tr == null)
            {
                string id = app.Store.Data.currentID, accessory = app.Store.Accessory(id);
                bool injured = app.Store.Remaining(id, now) > 0;
                string pose = Pose(injured, happy, tapping, false, false);
                float gazeX = happy ? 0 : Pets.Clamp((mx - 320) / 180, -1, 1);
                float gazeY = happy ? 0 : Pets.Clamp((my - 165) / 180, -1, 1);
                // Photo pets have a continuously animated tail, even with a stationary cursor.
                if (id == lastID && !Pets.Custom.ContainsKey(id) && pose == lastPose && accessory == lastAccessory
                    && scale == lastScale && gazeX == lastGazeX && gazeY == lastGazeY) return;
                Graphics g = surface.Begin(scale);
                app.Art.Draw(g, id, pose, new RectangleF(200, 60, 240, 250), false, gazeX, gazeY, accessory, scale);
                if (happy) Bubble(g, "Purr... that feels nice.", 20, 12);
                Bubble(g, Pets.Name(id) + (injured ? "  /  healing" : "  /  with you"), 309, 10);
                if (surface.Present(Handle, Location))
                {
                    lastID = id; lastPose = pose; lastAccessory = accessory; lastScale = scale;
                    lastGazeX = gazeX; lastGazeY = gazeY;
                }
            }
            else
            {
                lastID = null;
                Graphics g = surface.Begin(scale);
                foreach (Actor actor in Actors(now))
                {
                    string pose = Pose(app.Store.Remaining(actor.ID, now) > 0, happy, tapping, actor.Greet, actor.Swat);
                    app.Art.Draw(g, actor.ID, pose, actor.Bounds, actor.Mirror,
                        (mx - actor.X - 120) / 180, (my - 165) / 180, app.Store.Accessory(actor.ID), scale);
                }
                double t = now - tr.startedAt;
                bool sameSpecies = Pets.Cat(tr.from) == Pets.Cat(tr.to);
                string text;
                if (sameSpecies) text = t < 1.5 ? "My turn to keep you company!" : t < 3.1 ? "Paw bump. You've got this!" : "See you next shift!";
                else text = t < 1.6 ? "Oh, it's you!" : t < 2.35 ? "Boop!" : t < 3.5 ? "Just getting a little bandage..." : Pets.Cat(tr.to) ? "Still here for you, bandage and all." : "A little rest back at the pet house.";
                Bubble(g, text, 16, 12);
                if (sameSpecies && t > 1.8 && t < 3.1) Spark(g, 340, 215);
                if (!sameSpecies && t > 1.95 && t < 2.35) Spark(g, Pets.Cat(tr.from) ? 308 : 372, 204);
                surface.Present(Handle, Location);
            }
        }
        private static void Spark(Graphics g, float x, float y)
        {
            using (Pen pen = new Pen(Color.FromArgb(230, 153, 75), 3)) for (int i = 0; i < 8; i++)
            { double a = i * Math.PI / 4; g.DrawLine(pen, x + (float)Math.Cos(a) * 10, y + (float)Math.Sin(a) * 10, x + (float)Math.Cos(a) * 22, y + (float)Math.Sin(a) * 22); }
        }
        private static void Bubble(Graphics g, string text, float y, float fontSize)
        {
            using (Font font = new Font("Comic Sans MS", fontSize, FontStyle.Regular, GraphicsUnit.Pixel))
            {
                SizeF size = g.MeasureString(text, font); RectangleF rect = new RectangleF(320 - (size.Width + 26) / 2, y, size.Width + 26, size.Height + 14);
                using (Brush paper = new SolidBrush(Color.FromArgb(246, 248, 244, 253))) using (GraphicsPath path = Rounded(rect, 12)) g.FillPath(paper, path);
                using (Brush ink = new SolidBrush(Color.FromArgb(71, 57, 79))) g.DrawString(text, font, ink, rect.X + 13, rect.Y + 7);
            }
        }
        internal static GraphicsPath Rounded(RectangleF r, float radius)
        {
            GraphicsPath p = new GraphicsPath(); float d = radius * 2;
            p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90); p.CloseFigure(); return p;
        }
        // GDI+ draws into the same premultiplied pixels that UpdateLayeredWindow reads.
        private sealed class FrameSurface : IDisposable
        {
            public readonly Size Size;
            private IntPtr dc, handle, previous;
            private Bitmap image;
            private Graphics graphics;
            public FrameSurface(Size size)
            {
                Size = size;
                try
                {
                    dc = Native.CreateCompatibleDC(IntPtr.Zero);
                    if (dc == IntPtr.Zero) throw new Win32Exception();
                    Native.BitmapInfoHeader info = new Native.BitmapInfoHeader {
                        headerSize = (uint)Marshal.SizeOf(typeof(Native.BitmapInfoHeader)),
                        width = size.Width, height = -size.Height, planes = 1, bitCount = 32
                    };
                    IntPtr pixels;
                    handle = Native.CreateDIBSection(dc, ref info, 0, out pixels, IntPtr.Zero, 0);
                    if (handle == IntPtr.Zero) throw new Win32Exception();
                    previous = Native.SelectObject(dc, handle);
                    if (previous == IntPtr.Zero) throw new Win32Exception();
                    image = new Bitmap(size.Width, size.Height, size.Width * 4, PixelFormat.Format32bppPArgb, pixels);
                    graphics = Graphics.FromImage(image);
                    graphics.SmoothingMode = SmoothingMode.AntiAlias;
                    graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    graphics.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
                }
                catch { Dispose(); throw; }
            }
            public Graphics Begin(float scale)
            {
                graphics.ResetTransform();
                graphics.Clear(Color.Transparent);
                graphics.ScaleTransform(scale, scale);
                return graphics;
            }
            public bool Present(IntPtr window, Point location)
            {
                graphics.Flush(FlushIntention.Sync);
                Native.POINT destination = new Native.POINT(location.X, location.Y), source = new Native.POINT(0, 0);
                Native.SIZE size = new Native.SIZE(Size.Width, Size.Height);
                Native.BLENDFUNCTION blend = new Native.BLENDFUNCTION { SourceConstantAlpha = 255, AlphaFormat = 1 };
                return Native.UpdateLayeredWindow(window, IntPtr.Zero, ref destination, ref size, dc, ref source, 0, ref blend, 2);
            }
            public void Dispose()
            {
                if (graphics != null) { graphics.Dispose(); graphics = null; }
                if (image != null) { image.Dispose(); image = null; }
                if (previous != IntPtr.Zero) { Native.SelectObject(dc, previous); previous = IntPtr.Zero; }
                if (handle != IntPtr.Zero) { Native.DeleteObject(handle); handle = IntPtr.Zero; }
                if (dc != IntPtr.Zero) { Native.DeleteDC(dc); dc = IntPtr.Zero; }
            }
        }
        private void CancelPendingPat()
        {
            patTimer.Stop(); pendingPatActor = null;
        }
        internal void CommitPendingPat()
        {
            patTimer.Stop(); string id = pendingPatActor; pendingPatActor = null;
            if (id == null || app.Quitting) return;
            // Never turn a healthy click into care for an injury that happened later,
            // or apply an old click to a new wound created after the old one healed.
            app.Pat(id, pendingPatDeadline);
        }
        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button == MouseButtons.Right) { petMenu.Show(this, e.Location); return; }
            if (e.Button != MouseButtons.Left) return;
            float scale = (float)app.Store.Data.scale; PointF point = new PointF(e.X / scale, e.Y / scale);
            pressedActor = null; pressedEye = false; doubleBody = false; dragging = false;
            // The label opens the house; it is not a petting target.
            if (point.Y >= 307) { CancelPendingPat(); app.ShowHouse(); return; }
            List<Actor> actors = Actors(Pets.Now);
            for (int i = actors.Count - 1; i >= 0; i--)
            {
                Actor actor = actors[i];
                if (!new RectangleF(actor.X + 20, 78, 200, 222).Contains(point)) continue;
                pressedActor = actor.ID;
                pressedEye = new RectangleF(actor.X + 64, 144, 46, 42).Contains(point)
                    || new RectangleF(actor.X + 130, 144, 46, 42).Contains(point);
                break;
            }
            if (pressedActor == null) return;
            doubleBody = !pressedEye && e.Clicks > 1;
            if (doubleBody) CancelPendingPat(); else CommitPendingPat();
            pointerDown = true; dragStart = Cursor.Position; windowStart = Location; Capture = true;
        }
        protected override void OnMouseMove(MouseEventArgs e)
        {
            base.OnMouseMove(e);
            if (!pointerDown) return;
            Point p = Cursor.Position;
            Size threshold = SystemInformation.DragSize;
            if (!dragging && (Math.Abs(p.X - dragStart.X) > threshold.Width / 2 || Math.Abs(p.Y - dragStart.Y) > threshold.Height / 2))
                dragging = true;
            if (dragging) Location = new Point(windowStart.X + p.X - dragStart.X, windowStart.Y + p.Y - dragStart.Y);
        }
        protected override void OnMouseUp(MouseEventArgs e)
        {
            base.OnMouseUp(e);
            if (e.Button != MouseButtons.Left || !pointerDown) return;
            Point releasedAt = Cursor.Position; Size threshold = SystemInformation.DragSize;
            if (Math.Abs(releasedAt.X - dragStart.X) > threshold.Width / 2 || Math.Abs(releasedAt.Y - dragStart.Y) > threshold.Height / 2) dragging = true;
            pointerDown = false; Capture = false;
            string target = pressedActor; pressedActor = null;
            if (dragging) { dragging = false; Constrain(); SavePosition(); return; }
            if (doubleBody) { app.ShowHouse(); return; }
            if (target == null) return;
            if (pressedEye)
            {
                // Each eye release is one pat, even during rapid repeated clicks.
                app.PetEyes(); app.Pat(target); return;
            }
            // A body single click waits for the system's double-click window.
            app.Store.Update(Pets.Now);
            double deadline;
            app.Store.Data.recoveryUntil.TryGetValue(target, out deadline);
            pendingPatActor = target; pendingPatDeadline = deadline; patTimer.Start();
        }
        protected override void OnMouseCaptureChanged(EventArgs e)
        {
            base.OnMouseCaptureChanged(e);
            if (!Capture && pointerDown) { pointerDown = false; dragging = false; pressedActor = null; }
        }
        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                if (surface != null) { surface.Dispose(); surface = null; }
                patTimer.Stop(); patTimer.Dispose(); petMenu.Dispose();
            }
            base.Dispose(disposing);
        }
    }

    internal sealed class PetCard : Control
    {
        private readonly CompanionContext app; public readonly string ID;
        private readonly Font caption = new Font("Segoe UI", 9);
        private readonly Font title = new Font("Segoe UI", 11, FontStyle.Bold);
        private bool onDuty;
        private int healingSeconds;
        private string accessory;
        public PetCard(CompanionContext context, string id)
        {
            app = context; ID = id; DoubleBuffered = true; Cursor = Cursors.Hand;
            SetStyle(ControlStyles.ResizeRedraw, true);
            AccessibleName = Pets.Name(id) + ", " + Pets.Breed(id); AccessibleRole = AccessibleRole.PushButton;
            TabStop = true; SetStyle(ControlStyles.Selectable, true); Click += delegate { app.Select(ID); };
            RefreshStatus();
        }
        public void RefreshStatus()
        {
            bool active = app.Store.Data.currentID == ID;
            int seconds = (int)Math.Ceiling(app.Store.Remaining(ID, Pets.Now));
            string item = app.Store.Accessory(ID);
            if (active == onDuty && seconds == healingSeconds && item == accessory) return;
            onDuty = active; healingSeconds = seconds; accessory = item;
            Invalidate();
        }
        public int PreferredCardHeight(float dpiScale)
        {
            return caption.Height * 3 + title.Height + (int)Math.Ceiling(120 * dpiScale);
        }
        protected override void OnKeyDown(KeyEventArgs e) { base.OnKeyDown(e); if (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter) { app.Select(ID); e.Handled = true; } }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            float scale = g.DpiX / 96f;
            int pad = (int)Math.Ceiling(9 * scale);
            if (Width <= pad * 2 || Height <= pad * 2) return;
            RectangleF bounds = new RectangleF(scale, scale, Width - 3 * scale, Height - 3 * scale);
            Color accent = Color.FromArgb(118, 90, 142);
            using (GraphicsPath path = PetWindow.Rounded(bounds, 14 * scale))
            using (Brush fill = new SolidBrush(onDuty ? Color.White : Color.FromArgb(249, 246, 253)))
            using (Pen outline = new Pen(onDuty ? accent : Color.FromArgb(222, 212, 231), (onDuty ? 2 : 1) * scale))
            { g.FillPath(fill, path); g.DrawPath(outline, path); }

            TextFormatFlags line = TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix | TextFormatFlags.EndEllipsis;
            TextFormatFlags centered = line | TextFormatFlags.HorizontalCenter;
            int captionHeight = (int)Math.Ceiling(caption.GetHeight(g));
            int nameHeight = (int)Math.Ceiling(title.GetHeight(g));
            Rectangle header = new Rectangle(pad, pad, Width - 2 * pad, captionHeight);
            TextRenderer.DrawText(g, Pets.Cat(ID) ? "CAT" : "DOG", caption, header, accent, line);
            if (onDuty) TextRenderer.DrawText(g, "ON DUTY", caption, header, accent, line | TextFormatFlags.Right);
            Rectangle nameBounds = new Rectangle(pad, Height - pad - 2 * captionHeight - nameHeight, header.Width, nameHeight);
            float artHeight = Math.Min(Math.Max(0, nameBounds.Top - header.Bottom), header.Width * 250f / 240);
            float artWidth = artHeight * 240 / 250;
            if (artHeight > 0)
                app.Art.Draw(g, ID, healingSeconds > 0 ? "injured" : "idle", new RectangleF((Width - artWidth) / 2, (header.Bottom + nameBounds.Top - artHeight) / 2, artWidth, artHeight), false, 0, 0, accessory);
            TextRenderer.DrawText(g, Pets.Name(ID), title, nameBounds, ForeColor, centered);
            Rectangle detail = new Rectangle(pad, nameBounds.Bottom, header.Width, captionHeight);
            TextRenderer.DrawText(g, Pets.Breed(ID), caption, detail, Color.FromArgb(105, 89, 118), centered);
            detail.Y += captionHeight;
            string status = healingSeconds > 0 ? "Healing " + Pets.Countdown(healingSeconds) : onDuty ? "Here for you" : "Click to take a shift";
            TextRenderer.DrawText(g, status, caption, detail, accent, centered);
            if (Focused) ControlPaint.DrawFocusRectangle(g, Rectangle.Inflate(ClientRectangle, -pad / 2, -pad / 2));
        }
        protected override void Dispose(bool disposing)
        {
            if (disposing) { caption.Dispose(); title.Dispose(); }
            base.Dispose(disposing);
        }
    }

    internal sealed class HouseWindow : Form
    {
        private readonly CompanionContext app;
        private readonly Label active = new Label(), notice = new Label(), error = new Label();
        private readonly List<PetCard> cards = new List<PetCard>();
        private readonly Button hide = new Button();
        private readonly TrackBar size = new TrackBar();
        private readonly Label affinity = new Label();
        private readonly ComboBox accessory = new ComboBox();
        private readonly Button createPet;
        private readonly TextBox petName = new TextBox { Width = 122, MaxLength = 32, AccessibleName = "New pet name" };
        private readonly ComboBox species = new ComboBox { Width = 78, AccessibleName = "New pet species", DropDownStyle = ComboBoxStyle.DropDownList };
        private readonly Panel grid;
        private readonly float dpiScale;
        private readonly Panel content;
        private readonly string[] accessories = { "none", "bow", "tie" };
        public HouseWindow(CompanionContext context)
        {
            app = context; Text = "PawShift / Pet house"; BackColor = Color.FromArgb(242, 237, 250);
            AutoScaleMode = AutoScaleMode.None;
            using (Graphics screen = Graphics.FromHwnd(IntPtr.Zero)) dpiScale = screen.DpiX / 96f;
            Font = new Font("Segoe UI", 9); ForeColor = Color.FromArgb(71, 57, 79);
            StartPosition = FormStartPosition.Manual;
            Rectangle area = Screen.FromPoint(Cursor.Position).WorkingArea;
            MinimumSize = new Size(Math.Min(area.Width, Px(360)), Math.Min(area.Height, Px(300)));
            Size = new Size(Math.Min(area.Width, Px(790)), Math.Min(area.Height, Px(860)));
            Location = new Point(area.Left + (area.Width - Width) / 2, area.Top + (area.Height - Height) / 2);
            content = new Panel { Dock = DockStyle.Fill, AutoScroll = true, Padding = new Padding(Px(16)) }; Controls.Add(content);
            TableLayoutPanel layout = new TableLayoutPanel { Dock = DockStyle.Top, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, ColumnCount = 1 };
            layout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            // Allow a column change to finish reflowing the table before updating the scrollbar.
            bool scrollUpdatePending = false;
            layout.SizeChanged += delegate {
                if (!IsHandleCreated || scrollUpdatePending) return;
                scrollUpdatePending = true;
                BeginInvoke((MethodInvoker)delegate {
                    scrollUpdatePending = false;
                    content.AutoScrollMinSize = new Size(0, layout.Height + content.Padding.Vertical);
                    content.PerformLayout();
                });
            };
            content.Controls.Add(layout);
            layout.SuspendLayout();
            layout.Controls.Add(Label("Who is keeping you company?", 18, FontStyle.Bold));
            active.AutoSize = true; active.Margin = new Padding(0, 5, 0, 12); layout.Controls.Add(active);
            layout.Controls.Add(Label("Create a companion from a photo", 11, FontStyle.Bold));
            layout.Controls.Add(Label("Choose a centered, front-facing JPEG or PNG. PawShift sketches a new pet locally.", 8, FontStyle.Regular));
            FlowLayoutPanel creator = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Fill };
            petName.Width = Px(122); species.Width = Px(80);
            creator.Controls.Add(Label("Name", 9, FontStyle.Regular)); creator.Controls.Add(petName);
            creator.Controls.Add(Label("Species", 9, FontStyle.Regular));
            species.Items.AddRange(new object[] {"Cat", "Dog"}); species.SelectedIndex=0; creator.Controls.Add(species);
            createPet = Button("Create from photo...", delegate { CreatePet(); }); creator.Controls.Add(createPet);
            layout.Controls.Add(creator);
            grid = new Panel { Dock = DockStyle.Top, Margin = new Padding(0, Px(4), 0, Px(8)) };
            grid.SizeChanged += delegate { ArrangeCards(); };
            foreach (string id in Pets.IDs) AddCard(id);
            layout.Controls.Add(grid);
            affinity.AutoSize = true; affinity.Margin = new Padding(0, 5, 0, 0); layout.Controls.Add(affinity);
            FlowLayoutPanel wardrobe = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Top, Margin = new Padding(0, 4, 0, 3) };
            wardrobe.Controls.Add(Label("Accessory", 9, FontStyle.Regular));
            accessory.DropDownStyle = ComboBoxStyle.DropDownList; accessory.Width = Px(104); accessory.AccessibleName = "Accessory";
            accessory.Items.AddRange(new object[] { "None", "Bow", "Necktie" });
            accessory.SelectionChangeCommitted += delegate
            {
                if (accessory.SelectedIndex >= 0 && app.Store.Data.transition == null)
                    app.Store.SetAccessory(app.Store.Data.currentID, accessories[accessory.SelectedIndex]);
                RefreshState();
            };
            wardrobe.Controls.Add(accessory);
            layout.Controls.Add(wardrobe);
            notice.AutoSize = true; notice.Margin = new Padding(0, 4, 0, 7); layout.Controls.Add(notice);
            Label rules = Label("Same species: a paw bump. First dog swat: a 3-hour wound.\nEach later swat or gentle click while injured removes 5 minutes.\nInjured cats can still join you; reaching zero heals them immediately.", 9, FontStyle.Regular); rules.ForeColor = Color.FromArgb(119, 104, 132); layout.Controls.Add(rules);
            FlowLayoutPanel options = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Top, Margin = new Padding(0, 8, 0, 0) };
            CheckBox keyboard = new CheckBox { Text = "Type together", AutoSize = true, Checked = app.Store.Data.keyboardEnabled, Margin = new Padding(0, 8, 16, 0) };
            keyboard.CheckedChanged += delegate { app.SetKeyboard(keyboard.Checked); }; options.Controls.Add(keyboard);
            options.Controls.Add(Button("Try a tap", delegate { app.Tap(); })); options.Controls.Add(Button("Back to corner", delegate { app.Pet.MoveToCorner(true); }));
            hide.Text = "Hide pet"; hide.AutoSize = true; hide.Click += delegate { app.ToggleHidden(); }; options.Controls.Add(hide);
            options.Controls.Add(Button("Quit", delegate { app.Quit(); })); layout.Controls.Add(options);
            FlowLayoutPanel sizing = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Top, Margin = new Padding(0, 5, 0, 0) };
            sizing.Controls.Add(Label("Pet size", 9, FontStyle.Regular)); size.Minimum = 65; size.Maximum = 140; size.TickFrequency = 15; size.Width = Px(190); size.Height = Px(38); size.Value = (int)(app.Store.Data.scale * 100);
            size.ValueChanged += delegate { app.SetScale(size.Value / 100.0); }; sizing.Controls.Add(size); layout.Controls.Add(sizing);
            error.AutoSize = true; error.ForeColor = Color.FromArgb(155, 68, 48); layout.Controls.Add(error);
            layout.Controls.Add(Label("Drag the pet to move it. Tap an eye for a smile. Right-click for options.\nClosing this house keeps your pet running. Quit before unplugging the drive.\nOnly key states are observed; typed text is never read or saved.", 8, FontStyle.Regular));
            FormClosing += delegate(object sender, FormClosingEventArgs e) { if (!app.Quitting && e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Hide(); } };
            foreach (Control section in layout.Controls)
                if (section is Label) section.Dock = DockStyle.Fill;
            layout.ResumeLayout(true);
            RefreshState();
        }
        private int Px(int logical) { return (int)Math.Round(logical * dpiScale); }
        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            content.AutoScrollPosition = Point.Empty;
        }
        private static Label Label(string text, float fontSize, FontStyle style) { return new Label { Text = text, AutoSize = true, UseMnemonic = false, Font = new Font("Segoe UI", fontSize, style), Margin = new Padding(0, 3, 0, 5) }; }
        private static Button Button(string text, EventHandler action) { Button b = new Button { Text = text, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, FlatStyle = FlatStyle.System }; b.Click += action; return b; }
        private void AddCard(string id)
        {
            PetCard card = new PetCard(app, id);
            cards.Add(card); grid.Controls.Add(card);
            ArrangeCards();
        }
        private void ArrangeCards()
        {
            if (cards.Count == 0 || grid.ClientSize.Width <= 0) return;
            int width = grid.ClientSize.Width, gap = Px(8);
            int columns = Math.Max(1, Math.Min(3, (width + gap) / (Px(170) + gap)));
            int cardHeight = cards[0].PreferredCardHeight(dpiScale);
            int available = width - (columns - 1) * gap;
            for (int index = 0; index < cards.Count; index++)
            {
                int column = index % columns;
                int x = column * available / columns;
                cards[index].SetBounds(column * gap + x, index / columns * (cardHeight + gap),
                    (column + 1) * available / columns - x, cardHeight);
            }
            int rows = (cards.Count + columns - 1) / columns;
            grid.Height = rows * cardHeight + (rows - 1) * gap;
        }
        private void CreatePet()
        {
            if (app.Store.Data.transition != null) return;
            if (String.IsNullOrWhiteSpace(petName.Text))
            {
                app.Notice="Give your new pet a name first."; RefreshState(); petName.Focus(); return;
            }
            using (OpenFileDialog picker = new OpenFileDialog())
            {
                picker.Title="Choose a front-facing pet photo";
                picker.Filter="Pet photos (*.jpg;*.jpeg;*.png)|*.jpg;*.jpeg;*.png";
                picker.RestoreDirectory = true;
                if (picker.ShowDialog(this) != DialogResult.OK) return;
                try
                {
                    string id=app.Art.CreateCompanion(petName.Text, species.SelectedIndex==0 ? "cat" : "dog", picker.FileName);
                    AddCard(id); app.Pet.AddToMenu(id); petName.Clear();
                    app.Notice=Pets.Name(id)+" joined the clubhouse. Select their card to start a shift.";
                }
                catch (Exception ex)
                {
                    if (!Artwork.IsPhotoError(ex)) throw;
                    string detail = ex is InvalidDataException ? ex.Message : "Check the image and make sure the portable folder is writable.";
                    MessageBox.Show(this, detail, "Could not create this pet", MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
            }
            RefreshState();
        }
        public void RefreshState()
        {
            if (IsDisposed) return;
            active.Text = app.Hidden ? "Your desktop companion is hidden." : Pets.Name(app.Store.Data.currentID) + " is keeping you company.";
            notice.Text = app.Notice; error.Text = app.Store.Error ?? ""; error.Visible = app.Store.Error != null; hide.Text = app.Hidden ? "Show pet" : "Hide pet";
            string id = app.Store.Data.currentID;
            int points = app.Store.Affinity(id);
            affinity.Text = Pets.Name(id) + "  /  Affinity " + points + "/100" +
                (points == 100 ? "  /  Bow and necktie unlocked" : "  /  +5 per pat. Bow and necktie unlock at 100.");
            bool ready = app.Store.Data.transition == null;
            accessory.Enabled = ready && points == 100;
            int selection = Array.IndexOf(accessories, app.Store.Accessory(id));
            if (accessory.SelectedIndex != selection) accessory.SelectedIndex = selection;
            createPet.Enabled = ready;
            foreach (PetCard card in cards) { card.Enabled = ready; card.RefreshStatus(); }
        }
    }

    public static class Program
    {
        private static string MutexName(string root)
        {
            using (SHA256 hash = SHA256.Create())
            {
                byte[] bytes = hash.ComputeHash(Encoding.UTF8.GetBytes(Path.GetFullPath(root).TrimEnd(Path.DirectorySeparatorChar).ToUpperInvariant()));
                return "Local\\PawShift.Portable." + BitConverter.ToString(bytes).Replace("-", "").Substring(0, 24);
            }
        }
        public static void Run(string root)
        {
            root = Path.GetFullPath(root); bool created;
            using (Mutex mutex = new Mutex(true, MutexName(root), out created))
            {
                if (!created)
                {
                    try { Directory.CreateDirectory(Path.Combine(root, "Data")); File.WriteAllText(Path.Combine(root, "Data", "show-windows.signal"), Guid.NewGuid().ToString()); }
                    catch { MessageBox.Show("PawShift is already running. Open its tray icon to show the pet house.", "PawShift"); }
                    return;
                }
                try
                {
                    Native.SetProcessDPIAware(); Application.EnableVisualStyles(); Application.SetCompatibleTextRenderingDefault(false);
                    Application.Run(new CompanionContext(root));
                }
                finally { mutex.ReleaseMutex(); }
            }
        }
    }
}
