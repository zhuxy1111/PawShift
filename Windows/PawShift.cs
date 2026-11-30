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
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace PawShift
{
    internal static class Pets
    {
        public static readonly string[] IDs = { "whiteCat", "brownCat", "blackCat", "golden", "samoyed", "collie" };
        public static readonly string[] Names = { "Mochi", "Cocoa", "Sesame", "Sunny", "Snowball", "Oreo" };
        public static readonly string[] Breeds = { "White cat", "Brown cat", "Black cat", "Golden retriever", "Samoyed", "Border collie" };
        public static bool Valid(string id) { return Array.IndexOf(IDs, id) >= 0; }
        public static bool Cat(string id) { return Array.IndexOf(IDs, id) >= 0 && Array.IndexOf(IDs, id) < 3; }
        public static string Name(string id) { int i = Array.IndexOf(IDs, id); return i < 0 ? "Pet" : Names[i]; }
        public static string Breed(string id) { int i = Array.IndexOf(IDs, id); return i < 0 ? "Pet" : Breeds[i]; }
        public static double Now { get { return (DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds; } }
        public static float Clamp(float v, float lo, float hi) { return Math.Max(lo, Math.Min(hi, v)); }
        public static float Lerp(float a, float b, double t) { float p = Clamp((float)t, 0, 1); return a + (b - a) * p * p * (3 - 2 * p); }
        public static string Countdown(double seconds) { int s = Math.Max(0, (int)Math.Ceiling(seconds)); return String.Format("{0:00}:{1:00}:{2:00}", s / 3600, s / 60 % 60, s % 60); }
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
        public SavedTransition transition { get; set; }
        public bool keyboardEnabled { get; set; }
        public double scale { get; set; }
        public bool hasPosition { get; set; }
        public int windowX { get; set; }
        public int windowY { get; set; }
        public SavedState() { currentID = "whiteCat"; recoveryUntil = new Dictionary<string, double>(); keyboardEnabled = true; scale = 1; }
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
                    if (loaded == null || !Pets.Valid(loaded.currentID) || loaded.recoveryUntil == null) throw new InvalidDataException();
                    foreach (KeyValuePair<string, double> entry in loaded.recoveryUntil)
                        if (!Pets.Cat(entry.Key) || Double.IsNaN(entry.Value) || Double.IsInfinity(entry.Value)) throw new InvalidDataException();
                    if (loaded.transition != null && (!Pets.Valid(loaded.transition.from) || !Pets.Valid(loaded.transition.to)
                        || Double.IsNaN(loaded.transition.startedAt) || Double.IsInfinity(loaded.transition.startedAt))) throw new InvalidDataException();
                    if (Double.IsNaN(loaded.scale) || Double.IsInfinity(loaded.scale)) loaded.scale = 1;
                    loaded.scale = Math.Max(0.65, Math.Min(1.4, loaded.scale));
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
        public string Select(string id, double now)
        {
            bool changed = Advance(now);
            try
            {
                if (!Pets.Valid(id)) return "Choose one of the six pets.";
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
            List<string> healed = new List<string>();
            foreach (KeyValuePair<string, double> entry in Data.recoveryUntil) if (entry.Value <= now) healed.Add(entry.Key);
            foreach (string id in healed) { Data.recoveryUntil.Remove(id); changed = true; }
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
        [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int key);
        [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT point);
        [DllImport("user32.dll")] public static extern IntPtr GetDC(IntPtr window);
        [DllImport("user32.dll")] public static extern int ReleaseDC(IntPtr window, IntPtr dc);
        [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleDC(IntPtr dc);
        [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr dc);
        [DllImport("gdi32.dll")] public static extern IntPtr SelectObject(IntPtr dc, IntPtr obj);
        [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr obj);
        [DllImport("user32.dll", SetLastError = true)] public static extern bool UpdateLayeredWindow(IntPtr window, IntPtr dstDC, ref POINT dst, ref SIZE size, IntPtr srcDC, ref POINT src, int colorKey, ref BLENDFUNCTION blend, int flags);
        [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr icon);
        [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool MoveFileEx(string existing, string destination, int flags);
    }

    internal sealed class Artwork : IDisposable
    {
        private readonly Dictionary<string, Bitmap> images = new Dictionary<string, Bitmap>();
        public Artwork(string root)
        {
            string[] poses = { "idle", "happy", "injured", "injuredHappy", "tap0", "tap1", "injuredTap0", "injuredTap1", "greet", "swat", "injuredGreet", "injuredSwat" };
            foreach (string id in Pets.IDs) foreach (string pose in poses)
            {
                string path = Path.Combine(root, "Windows", "Assets", id + "-" + pose + ".png");
                using (Image source = Image.FromFile(path)) images[id + "-" + pose] = new Bitmap(source);
            }
        }
        public void Draw(Graphics g, string id, string pose, RectangleF bounds, bool mirror, float gazeX, float gazeY)
        {
            GraphicsState state = g.Save();
            g.TranslateTransform(mirror ? bounds.Right : bounds.Left, bounds.Top);
            g.ScaleTransform((mirror ? -1 : 1) * bounds.Width / 240f, bounds.Height / 250f);
            g.DrawImage(images[id + "-" + pose], new RectangleF(0, 0, 240, 250));
            if (pose != "happy" && pose != "injuredHappy")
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
            g.Restore(state);
        }
        public void Dispose() { foreach (Bitmap image in images.Values) image.Dispose(); images.Clear(); }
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
        private int ticks;
        private double heldSince = -1, lastRepeat;
        public CompanionContext(string folder)
        {
            root = folder; Store = new PetStore(root); Art = new Artwork(root);
            stopToken = ReadSignal("stop-windows.signal"); showToken = ReadSignal("show-windows.signal");
            Pet = new PetWindow(this); MainForm = Pet; House = new HouseWindow(this);
            tray.Text = "PawShift - Desktop companions"; tray.Icon = SystemIcons.Application;
            tray.ContextMenuStrip = Menu(false); tray.DoubleClick += delegate { ShowHouse(); }; tray.Visible = true;
            timer.Interval = 16; timer.Tick += Tick;
            Pet.Show(); Pet.Render(); House.Show(); timer.Start();
            if (Store.Error != null) Notice = Store.Error;
        }
        private string ReadSignal(string name) { try { string path = Path.Combine(root, "Data", name); return File.Exists(path) ? File.ReadAllText(path) : null; } catch { return null; } }
        private void Tick(object sender, EventArgs e)
        {
            bool hadTransition = Store.Data.transition != null;
            bool changed = Store.Update(Pets.Now);
            if (hadTransition && Store.Data.transition == null) Notice = Pets.Name(Store.Data.currentID) + " is here. Tap an eye for a little smile.";
            PollKeys();
            if (!Hidden) Pet.Render();
            ticks++;
            if (changed || ticks % 60 == 0) House.RefreshState();
            if (ticks % 30 == 0)
            {
                string stop = ReadSignal("stop-windows.signal");
                if (stop != null && stop != stopToken) { Quit(); return; }
                string show = ReadSignal("show-windows.signal");
                if (show != null && show != showToken) { showToken = show; ShowHouse(); }
            }
        }
        private void PollKeys()
        {
            if (!Store.Data.keyboardEnabled) { Array.Clear(pressed, 0, pressed.Length); heldSince = -1; return; }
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
            if (Store.Pat(id, Pets.Now, maximumDeadline))
                Notice = Store.Remaining(id, Pets.Now) > 0 ? Pets.Name(id) + " feels better. Five minutes less to heal." : Pets.Name(id) + " is all healed!";
            House.RefreshState();
        }
        public void ShowHouse() { House.Show(); House.WindowState = FormWindowState.Normal; House.Activate(); }
        public void ToggleHidden() { Hidden = !Hidden; if (Hidden) Pet.Hide(); else { Pet.Show(); Pet.Render(); } House.RefreshState(); }
        public void SetKeyboard(bool enabled) { Store.Data.keyboardEnabled = enabled; Store.Save(); }
        public void SetScale(double scale) { Store.Data.scale = Math.Max(0.65, Math.Min(1.4, scale)); Pet.ApplyScale(); Store.Save(); }
        public ContextMenuStrip Menu(bool pets)
        {
            ContextMenuStrip menu = new ContextMenuStrip();
            if (pets)
            {
                foreach (string id in Pets.IDs)
                {
                    string chosen = id;
                    ToolStripMenuItem item = new ToolStripMenuItem(Pets.Name(id) + " / " + Pets.Breed(id));
                    item.Click += delegate { Select(chosen); }; menu.Items.Add(item);
                }
                menu.Items.Add(new ToolStripSeparator());
            }
            menu.Items.Add("Open pet house", null, delegate { ShowHouse(); });
            menu.Items.Add("Show / hide pet", null, delegate { ToggleHidden(); });
            menu.Items.Add("Quit PawShift", null, delegate { Quit(); });
            return menu;
        }
        public void Quit()
        {
            if (Quitting) return; Quitting = true; timer.Stop();
            Pet.SavePosition(); Store.Save(); tray.Visible = false; tray.Dispose();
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
        protected override bool ShowWithoutActivation { get { return true; } }
        protected override CreateParams CreateParams { get { CreateParams p = base.CreateParams; p.ExStyle |= 0x80000 | 0x80 | 0x08000000; return p; } }
        protected override void WndProc(ref Message m) { if (m.Msg == 0x21) { m.Result = new IntPtr(3); return; } base.WndProc(ref m); }
        protected override void OnPaint(PaintEventArgs e) { }
        protected override void OnPaintBackground(PaintEventArgs e) { }
        public void ApplyScale()
        {
            int center = Left + Width / 2, bottom = Bottom;
            Size = new Size((int)(640 * app.Store.Data.scale), (int)(340 * app.Store.Data.scale));
            Location = new Point(center - Width / 2, bottom - Height); Constrain(); SavePosition(); Render();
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
        public void SavePosition() { app.Store.Data.windowX = Left; app.Store.Data.windowY = Top; app.Store.Data.hasPosition = true; app.Store.Save(); }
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
        public void Render()
        {
            if (!IsHandleCreated || !Visible || Width <= 0 || Height <= 0) return;
            using (Bitmap bitmap = new Bitmap(Width, Height, PixelFormat.Format32bppArgb))
            {
                using (Graphics g = Graphics.FromImage(bitmap))
                {
                    g.Clear(Color.Transparent); g.SmoothingMode = SmoothingMode.AntiAlias; g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
                    float scale = (float)app.Store.Data.scale; g.ScaleTransform(scale, scale);
                    Native.POINT cursor; Native.GetCursorPos(out cursor);
                    float mx = (cursor.x - Left) / scale, my = (cursor.y - Top) / scale;
                    double now = Pets.Now;
                    foreach (Actor actor in Actors(now))
                    {
                        bool injured = app.Store.Remaining(actor.ID, now) > 0;
                        bool happy = app.Now < app.HappyUntil;
                        double tapping = app.Now - app.LastTap;
                        string pose = injured ? "injured" : "idle";
                        if (tapping >= 0 && tapping < 0.65) pose = (injured ? "injuredTap" : "tap") + ((app.TapSide + (int)(tapping * 12)) % 2).ToString();
                        if (actor.Greet) pose = injured ? "injuredGreet" : "greet";
                        if (actor.Swat) pose = injured ? "injuredSwat" : "swat";
                        if (happy) pose = injured ? "injuredHappy" : "happy";
                        app.Art.Draw(g, actor.ID, pose, actor.Bounds, actor.Mirror,
                            (mx - actor.X - 120) / 180, (my - 165) / 180);
                    }
                    SavedTransition tr = app.Store.Data.transition;
                    if (tr != null)
                    {
                        double t = now - tr.startedAt;
                        string text;
                        if (Pets.Cat(tr.from) == Pets.Cat(tr.to)) text = t < 1.5 ? "My turn to keep you company!" : t < 3.1 ? "Paw bump. You've got this!" : "See you next shift!";
                        else text = t < 1.6 ? "Oh, it's you!" : t < 2.35 ? "Boop!" : t < 3.5 ? "Just getting a little bandage..." : Pets.Cat(tr.to) ? "Still here for you, bandage and all." : "A little rest back at the pet house.";
                        Bubble(g, text, 16, 12);
                        if (Pets.Cat(tr.from) == Pets.Cat(tr.to))
                        { if (t > 1.8 && t < 3.1) Spark(g, 340, 215); }
                        else if (t > 1.95 && t < 2.35) Spark(g, Pets.Cat(tr.from) ? 308 : 372, 204);
                    }
                    else
                    {
                        if (app.Now < app.HappyUntil) Bubble(g, "Purr... that feels nice.", 20, 12);
                        Bubble(g, Pets.Name(app.Store.Data.currentID) + (app.Store.Remaining(app.Store.Data.currentID, now) > 0 ? "  /  healing" : "  /  with you"), 309, 10);
                    }
                }
                SetBitmap(bitmap);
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
        private void SetBitmap(Bitmap bitmap)
        {
            IntPtr screen = Native.GetDC(IntPtr.Zero), memory = IntPtr.Zero, handle = IntPtr.Zero, previous = IntPtr.Zero;
            try
            {
                memory = Native.CreateCompatibleDC(screen); handle = bitmap.GetHbitmap(Color.FromArgb(0)); previous = Native.SelectObject(memory, handle);
                Native.POINT destination = new Native.POINT(Left, Top), source = new Native.POINT(0, 0);
                Native.SIZE size = new Native.SIZE(bitmap.Width, bitmap.Height);
                Native.BLENDFUNCTION blend = new Native.BLENDFUNCTION { BlendOp = 0, BlendFlags = 0, SourceConstantAlpha = 255, AlphaFormat = 1 };
                Native.UpdateLayeredWindow(Handle, screen, ref destination, ref size, memory, ref source, 0, ref blend, 2);
            }
            finally
            {
                if (previous != IntPtr.Zero) Native.SelectObject(memory, previous);
                if (handle != IntPtr.Zero) Native.DeleteObject(handle);
                if (memory != IntPtr.Zero) Native.DeleteDC(memory);
                if (screen != IntPtr.Zero) Native.ReleaseDC(IntPtr.Zero, screen);
            }
        }
        private void CancelPendingPat()
        {
            patTimer.Stop(); pendingPatActor = null;
        }
        private void CommitPendingPat()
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
            if (app.Store.Data.recoveryUntil.TryGetValue(target, out deadline) && deadline > Pets.Now)
            {
                pendingPatActor = target; pendingPatDeadline = deadline; patTimer.Start();
            }
        }
        protected override void OnMouseCaptureChanged(EventArgs e)
        {
            base.OnMouseCaptureChanged(e);
            if (!Capture && pointerDown) { pointerDown = false; dragging = false; pressedActor = null; }
        }
        protected override void Dispose(bool disposing)
        {
            if (disposing) { patTimer.Stop(); patTimer.Dispose(); petMenu.Dispose(); }
            base.Dispose(disposing);
        }
    }

    internal sealed class PetCard : Control
    {
        private readonly CompanionContext app; public readonly string ID;
        public PetCard(CompanionContext context, string id)
        {
            app = context; ID = id; DoubleBuffered = true; Cursor = Cursors.Hand; Dock = DockStyle.Fill; Margin = new Padding(6);
            AccessibleName = Pets.Name(id) + ", " + Pets.Breed(id); AccessibleRole = AccessibleRole.PushButton;
            TabStop = true; SetStyle(ControlStyles.Selectable, true); Click += delegate { app.Select(ID); };
        }
        protected override void OnKeyDown(KeyEventArgs e) { base.OnKeyDown(e); if (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter) { app.Select(ID); e.Handled = true; } }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            bool active = app.Store.Data.currentID == ID; double remaining = app.Store.Remaining(ID, Pets.Now);
            RectangleF bounds = new RectangleF(1, 1, Width - 3, Height - 3);
            using (GraphicsPath path = PetWindow.Rounded(bounds, 15)) using (Brush fill = new SolidBrush(active ? Color.White : Color.FromArgb(249, 246, 253)))
            using (Pen outline = new Pen(active ? Color.FromArgb(136, 112, 156) : Color.FromArgb(222, 212, 231), active ? 2 : 1)) { g.FillPath(fill, path); g.DrawPath(outline, path); }
            using (Font small = new Font("Comic Sans MS", 8)) using (Font name = new Font("Comic Sans MS", 11, FontStyle.Bold))
            {
                TextRenderer.DrawText(g, Pets.Cat(ID) ? "CAT" : "DOG", small, new Point(13, 11), Color.FromArgb(136, 112, 156));
                if (active) TextRenderer.DrawText(g, "ON DUTY", small, new Rectangle(Width - 80, 11, 68, 16), Color.FromArgb(136, 112, 156), TextFormatFlags.Right);
                float h = Math.Max(80, Height - 83); float w = h * 240 / 250;
                app.Art.Draw(g, ID, remaining > 0 ? "injured" : "idle", new RectangleF((Width - w) / 2, 27, w, h), false, 0, 0);
                TextRenderer.DrawText(g, Pets.Name(ID), name, new Rectangle(4, Height - 57, Width - 8, 22), Color.FromArgb(71, 57, 79), TextFormatFlags.HorizontalCenter);
                TextRenderer.DrawText(g, Pets.Breed(ID), small, new Rectangle(4, Height - 35, Width - 8, 17), Color.FromArgb(119, 104, 132), TextFormatFlags.HorizontalCenter);
                TextRenderer.DrawText(g, remaining > 0 ? "Healing " + Pets.Countdown(remaining) : active ? "Here for you" : "Click to take a shift", small, new Rectangle(4, Height - 19, Width - 8, 16), Color.FromArgb(134, 117, 147), TextFormatFlags.HorizontalCenter);
            }
            if (Focused) ControlPaint.DrawFocusRectangle(g, new Rectangle(5, 5, Width - 10, Height - 10));
        }
    }

    internal sealed class HouseWindow : Form
    {
        private readonly CompanionContext app;
        private readonly Label active = new Label(), notice = new Label(), error = new Label();
        private readonly List<PetCard> cards = new List<PetCard>();
        private readonly Button hide = new Button();
        private readonly TrackBar size = new TrackBar();
        public HouseWindow(CompanionContext context)
        {
            app = context; Text = "PawShift / Pet house"; BackColor = Color.FromArgb(242, 237, 250);
            Font = new Font("Comic Sans MS", 9); ForeColor = Color.FromArgb(71, 57, 79);
            ClientSize = new Size(650, 790); MinimumSize = new Size(640, 780); StartPosition = FormStartPosition.CenterScreen;
            AutoScaleMode = AutoScaleMode.Dpi;
            Panel content = new Panel { Dock = DockStyle.Fill, AutoScroll = true, Padding = new Padding(24) }; Controls.Add(content);
            TableLayoutPanel layout = new TableLayoutPanel { Dock = DockStyle.Top, AutoSize = true, ColumnCount = 1, RowCount = 8, Padding = new Padding(0) }; content.Controls.Add(layout);
            Label eyebrow = Label("PAWSHIFT / DESKTOP COMPANIONS", 10, FontStyle.Bold); eyebrow.ForeColor = Color.FromArgb(136, 112, 156); layout.Controls.Add(eyebrow);
            layout.Controls.Add(Label("Who is keeping you company?", 22, FontStyle.Bold));
            active.AutoSize = true; active.Margin = new Padding(0, 5, 0, 12); layout.Controls.Add(active);
            TableLayoutPanel grid = new TableLayoutPanel { Width = 590, Height = 414, Dock = DockStyle.Top, ColumnCount = 3, RowCount = 2, Margin = new Padding(0, 0, 0, 8) };
            for (int n = 0; n < 3; n++) grid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100f / 3));
            grid.RowStyles.Add(new RowStyle(SizeType.Percent, 50)); grid.RowStyles.Add(new RowStyle(SizeType.Percent, 50));
            foreach (string id in Pets.IDs) { PetCard card = new PetCard(app, id); cards.Add(card); grid.Controls.Add(card); }
            layout.Controls.Add(grid);
            notice.AutoSize = true; notice.MaximumSize = new Size(590, 0); notice.Margin = new Padding(0, 4, 0, 7); layout.Controls.Add(notice);
            Label rules = Label("Same species: a paw bump. First dog swat: a 3-hour wound.\nEach later swat or gentle click while injured removes 5 minutes.\nInjured cats can still join you; reaching zero heals them immediately.", 9, FontStyle.Regular); rules.ForeColor = Color.FromArgb(119, 104, 132); layout.Controls.Add(rules);
            FlowLayoutPanel options = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Top, Margin = new Padding(0, 8, 0, 0) };
            CheckBox keyboard = new CheckBox { Text = "Type together", AutoSize = true, Checked = app.Store.Data.keyboardEnabled, Margin = new Padding(0, 8, 16, 0) };
            keyboard.CheckedChanged += delegate { app.SetKeyboard(keyboard.Checked); }; options.Controls.Add(keyboard);
            options.Controls.Add(Button("Try a tap", delegate { app.Tap(); })); options.Controls.Add(Button("Back to corner", delegate { app.Pet.MoveToCorner(true); }));
            hide.Text = "Hide pet"; hide.AutoSize = true; hide.Click += delegate { app.ToggleHidden(); }; options.Controls.Add(hide);
            options.Controls.Add(Button("Quit", delegate { app.Quit(); })); layout.Controls.Add(options);
            FlowLayoutPanel sizing = new FlowLayoutPanel { AutoSize = true, Dock = DockStyle.Top, Margin = new Padding(0, 5, 0, 0) };
            sizing.Controls.Add(Label("Pet size", 9, FontStyle.Regular)); size.Minimum = 65; size.Maximum = 140; size.TickFrequency = 15; size.Width = 230; size.Height = 38; size.Value = (int)(app.Store.Data.scale * 100);
            size.ValueChanged += delegate { app.SetScale(size.Value / 100.0); }; sizing.Controls.Add(size); layout.Controls.Add(sizing);
            error.AutoSize = true; error.MaximumSize = new Size(590, 0); error.ForeColor = Color.FromArgb(155, 68, 48); layout.Controls.Add(error);
            layout.Controls.Add(Label("Drag the pet to move it. Tap an eye for a smile. Right-click for options.\nClosing this house keeps your pet running. Quit before unplugging the drive.\nOnly key states are observed; typed text is never read or saved.", 8, FontStyle.Regular));
            FormClosing += delegate(object sender, FormClosingEventArgs e) { if (!app.Quitting && e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Hide(); } };
            RefreshState();
        }
        private static Label Label(string text, float fontSize, FontStyle style) { return new Label { Text = text, AutoSize = true, Font = new Font("Comic Sans MS", fontSize, style), Margin = new Padding(0, 3, 0, 5) }; }
        private static Button Button(string text, EventHandler action) { Button b = new Button { Text = text, AutoSize = true, FlatStyle = FlatStyle.System }; b.Click += action; return b; }
        public void RefreshState()
        {
            if (IsDisposed) return;
            active.Text = app.Hidden ? "Your desktop companion is hidden." : Pets.Name(app.Store.Data.currentID) + " is keeping you company.";
            notice.Text = app.Notice; error.Text = app.Store.Error ?? ""; error.Visible = app.Store.Error != null; hide.Text = app.Hidden ? "Show pet" : "Hide pet";
            foreach (PetCard card in cards) { card.Enabled = app.Store.Data.transition == null; card.Invalidate(); }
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
