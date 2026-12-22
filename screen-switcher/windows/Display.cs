using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;

namespace ScreenSwitcher
{
    public enum ScreenLayout { Internal = 1, Clone = 2, Extend = 4, External = 8 }

    public struct Mode : IEquatable<Mode>
    {
        public int Width, Height, Hz;
        public bool Equals(Mode o) { return Width == o.Width && Height == o.Height && Hz == o.Hz; }
        public override bool Equals(object o) { return o is Mode && Equals((Mode)o); }
        public override int GetHashCode() { return Width * 31 + Height * 7 + Hz; }
        public override string ToString() { return Width + " × " + Height + (Hz > 1 ? ", " + Hz + " Гц" : ""); }
    }

    public class Screen1
    {
        public string Device;        // \\.\DISPLAY1
        public string Name;
        public bool Internal;
        public Mode Current;
        public Mode? Native;         // родное разрешение по данным самого экрана
        public List<Mode> Modes = new List<Mode>();
    }

    public class Snapshot { public byte[] Paths, Modes; public uint PathCount, ModeCount; }

    // Все обращения к Windows собраны здесь.
    public static class Display
    {
        const uint QDC_ALL_PATHS = 1, QDC_ONLY_ACTIVE_PATHS = 2;
        const uint SDC_USE_SUPPLIED = 0x20, SDC_APPLY = 0x80, SDC_SAVE = 0x200, SDC_ALLOW_CHANGES = 0x400;
        const int PathSize = 72, ModeSize = 64;

        [StructLayout(LayoutKind.Sequential)] public struct Header { public uint type, size, adapterLow; public int adapterHigh; public uint id; }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct SourceName { public Header h; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string gdi; }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct TargetName
        {
            public Header h; public uint flags, tech; public ushort mfg, product; public uint connector;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string friendly;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string path;
        }
        [StructLayout(LayoutKind.Sequential)]
        public struct PreferredMode
        {
            public Header h; public uint width, height, pad;
            public ulong pixelRate; public uint hNum, hDen, vNum, vDen, aw, ah, tw, th, standard, scan;
        }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct DEVMODE
        {
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string name;
            public ushort specVersion, driverVersion, size, driverExtra; public uint fields;
            public int x, y; public uint orientation, fixedOutput;
            public short color, duplex, yres, tt, collate;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string form;
            public ushort logPixels; public uint bpp, width, height, flags, hz;
            public uint r1, r2, r3, r4, r5, r6, r7, r8;
        }

        [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint flags, out uint paths, out uint modes);
        [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint flags, ref uint nPaths, [Out] byte[] paths, ref uint nModes, [Out] byte[] modes, IntPtr topology);
        [DllImport("user32.dll")] static extern int SetDisplayConfig(uint nPaths, byte[] paths, uint nModes, byte[] modes, uint flags);
        [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref SourceName s);
        [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref TargetName s);
        [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(ref PreferredMode s);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettingsExW(string dev, int n, ref DEVMODE dm, uint flags);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsExW(string dev, ref DEVMODE dm, IntPtr hwnd, uint flags, IntPtr p);

        static Snapshot Query(uint flags)
        {
            // Набор экранов может измениться между двумя вызовами, тогда Windows отвечает 122.
            for (int i = 0; ; i++)
            {
                uint np, nm;
                Check(GetDisplayConfigBufferSizes(flags, out np, out nm));
                var s = new Snapshot { Paths = new byte[Math.Max(1, np) * PathSize], Modes = new byte[Math.Max(1, nm) * ModeSize] };
                int r = QueryDisplayConfig(flags, ref np, s.Paths, ref nm, s.Modes, IntPtr.Zero);
                if (r == 122 && i < 5) continue;
                Check(r);
                s.PathCount = np; s.ModeCount = nm;
                return s;
            }
        }

        static void Check(int r)
        {
            if (r != 0) throw new Exception("Windows не смогла это сделать (код " + r + ").");
        }

        static bool IsInternal(uint tech) { return tech == 0x80000000 || tech == 6 || tech == 11 || tech == 13; }

        // Смещения в DISPLAYCONFIG_PATH_INFO: источник 0..19, приёмник 20..67, флаги 68.
        static uint U(byte[] b, uint path, int off) { return BitConverter.ToUInt32(b, (int)path * PathSize + off); }

        public static Snapshot Save() { return Query(QDC_ONLY_ACTIVE_PATHS); }

        public static void Restore(Snapshot s)
        {
            Check(SetDisplayConfig(s.PathCount, s.Paths, s.ModeCount, s.Modes,
                SDC_USE_SUPPLIED | SDC_APPLY | SDC_SAVE | SDC_ALLOW_CHANGES));
        }

        // Подключённые экраны, включая выключенные сейчас.
        public static void Connected(out int inside, out int outside)
        {
            var s = Query(QDC_ALL_PATHS);
            var seen = new HashSet<string>();
            inside = outside = 0;
            for (uint i = 0; i < s.PathCount; i++)
            {
                if (U(s.Paths, i, 60) == 0) continue; // targetAvailable
                if (!seen.Add(U(s.Paths, i, 20) + "/" + U(s.Paths, i, 24) + "/" + U(s.Paths, i, 28))) continue;
                if (IsInternal(U(s.Paths, i, 36))) inside++; else outside++;
            }
        }

        public static void Apply(ScreenLayout l)
        {
            Check(SetDisplayConfig(0, null, 0, null, (uint)l | SDC_APPLY));
        }

        public static List<Screen1> Active()
        {
            var s = Query(QDC_ONLY_ACTIVE_PATHS);
            var list = new List<Screen1>();
            for (uint i = 0; i < s.PathCount; i++)
            {
                var src = new SourceName { h = MakeHeader(1, typeof(SourceName), s.Paths, i, 0) };
                if (DisplayConfigGetDeviceInfo(ref src) != 0) continue;
                var tn = new TargetName { h = MakeHeader(2, typeof(TargetName), s.Paths, i, 20) };
                bool named = DisplayConfigGetDeviceInfo(ref tn) == 0;
                bool inside = IsInternal(U(s.Paths, i, 36));
                string name = inside ? "Экран ноутбука" : named && !string.IsNullOrEmpty(tn.friendly) ? tn.friendly : "Внешний экран";

                var same = list.FirstOrDefault(x => x.Device == src.gdi);
                if (same != null) { same.Name += " + " + name; same.Native = null; continue; } // режим «Одинаково»

                var scr = new Screen1 { Device = src.gdi, Name = name, Internal = inside, Modes = ReadModes(src.gdi) };
                var dm = NewDevMode();
                if (EnumDisplaySettingsExW(src.gdi, -1, ref dm, 0)) scr.Current = ToMode(dm);
                var pm = new PreferredMode { h = MakeHeader(3, typeof(PreferredMode), s.Paths, i, 20) };
                if (DisplayConfigGetDeviceInfo(ref pm) == 0 && pm.width > 0)
                    scr.Native = Best(scr.Modes, (int)pm.width, (int)pm.height);
                list.Add(scr);
            }
            return list;
        }

        public static Mode? Best(IEnumerable<Mode> modes, int w, int h)
        {
            var m = modes.Where(x => x.Width == w && x.Height == h).OrderByDescending(x => x.Hz).ToList();
            return m.Count > 0 ? m[0] : (Mode?)null;
        }

        static Header MakeHeader(uint type, Type t, byte[] p, uint i, int off)
        {
            return new Header { type = type, size = (uint)Marshal.SizeOf(t), adapterLow = U(p, i, off), adapterHigh = (int)U(p, i, off + 4), id = U(p, i, off + 8) };
        }

        static DEVMODE NewDevMode() { return new DEVMODE { size = (ushort)Marshal.SizeOf(typeof(DEVMODE)) }; }
        static Mode ToMode(DEVMODE d) { return new Mode { Width = (int)d.width, Height = (int)d.height, Hz = (int)d.hz }; }

        static List<Mode> ReadModes(string dev)
        {
            var set = new HashSet<Mode>();
            var dm = NewDevMode();
            for (int n = 0; EnumDisplaySettingsExW(dev, n, ref dm, 0); n++)
                if (dm.bpp == 32) set.Add(ToMode(dm));
            return set.OrderByDescending(m => m.Width).ThenByDescending(m => m.Height).ThenByDescending(m => m.Hz).ToList();
        }

        public static void SetMode(string dev, Mode m)
        {
            var dm = NewDevMode();
            dm.width = (uint)m.Width; dm.height = (uint)m.Height; dm.hz = (uint)m.Hz;
            dm.fields = 0x80000 | 0x100000 | 0x400000;
            if (ChangeDisplaySettingsExW(dev, ref dm, IntPtr.Zero, 2, IntPtr.Zero) != 0) // сначала проверка
                throw new Exception("Экран не поддерживает режим " + m + ".");
            int r = ChangeDisplaySettingsExW(dev, ref dm, IntPtr.Zero, 1, IntPtr.Zero); // с сохранением
            if (r != 0) throw new Exception("Не удалось поставить " + m + " (код " + r + ").");
        }
    }
}
