using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Management;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

namespace NotchDisplayHelper
{
    class Program
    {
        [StructLayout(LayoutKind.Sequential)]
        struct RECT { public int left, top, right, bottom; }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
        struct MONITORINFOEX
        {
            public int cbSize;
            public RECT rcMonitor;
            public RECT rcWork;
            public uint dwFlags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
            public string szDevice;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct PHYSICAL_MONITOR
        {
            public IntPtr hPhysicalMonitor;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            public string szPhysicalMonitorDescription;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
        struct RAMP
        {
            [MarshalAs(UnmanagedType.ByValArray, SizeConst = 256)]
            public ushort[] Red;
            [MarshalAs(UnmanagedType.ByValArray, SizeConst = 256)]
            public ushort[] Green;
            [MarshalAs(UnmanagedType.ByValArray, SizeConst = 256)]
            public ushort[] Blue;
        }

        delegate bool MonitorEnumDelegate(IntPtr hMonitor, IntPtr hdcMonitor, ref RECT lprcMonitor, IntPtr dwData);

        [DllImport("user32.dll")]
        static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr lprcClip, MonitorEnumDelegate lpfnEnum, IntPtr dwData);

        [DllImport("user32.dll", CharSet = CharSet.Auto)]
        static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFOEX lpmi);

        [DllImport("dxva2.dll", SetLastError = true)]
        static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr hMonitor, out uint pdwNumberOfPhysicalMonitors);

        [DllImport("dxva2.dll", SetLastError = true)]
        static extern bool GetPhysicalMonitorsFromHMONITOR(IntPtr hMonitor, uint dwPhysicalMonitorArraySize, [Out] PHYSICAL_MONITOR[] pPhysicalMonitorArray);

        [DllImport("dxva2.dll", SetLastError = true)]
        static extern bool DestroyPhysicalMonitors(uint dwPhysicalMonitorArraySize, [In] PHYSICAL_MONITOR[] pPhysicalMonitorArray);

        [DllImport("dxva2.dll", SetLastError = true)]
        static extern bool GetMonitorBrightness(IntPtr hMonitor, out uint pdwMinimumBrightness, out uint pdwCurrentBrightness, out uint pdwMaximumBrightness);

        [DllImport("dxva2.dll", SetLastError = true)]
        static extern bool SetMonitorBrightness(IntPtr hMonitor, uint dwNewBrightness);

        [DllImport("dxva2.dll", SetLastError = true)]
        static extern bool GetMonitorContrast(IntPtr hMonitor, out uint pdwMinimumContrast, out uint pdwCurrentContrast, out uint pdwMaximumContrast);

        [DllImport("dxva2.dll", SetLastError = true)]
        static extern bool SetMonitorContrast(IntPtr hMonitor, uint dwNewContrast);

        [DllImport("gdi32.dll", CharSet = CharSet.Auto)]
        static extern IntPtr CreateDC(string lpszDriver, string lpszDevice, string lpszOutput, IntPtr lpInitData);

        [DllImport("gdi32.dll")]
        static extern bool DeleteDC(IntPtr hdc);

        [DllImport("gdi32.dll")]
        static extern bool SetDeviceGammaRamp(IntPtr hDC, ref RAMP lpRamp);

        [DllImport("user32.dll")]
        static extern IntPtr GetForegroundWindow();

        [DllImport("user32.dll")]
        static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

        [DllImport("user32.dll")]
        static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

        [StructLayout(LayoutKind.Sequential)]
        struct SYSTEM_POWER_STATUS
        {
            public byte ACLineStatus;
            public byte BatteryFlag;
            public byte BatteryLifePercent;
            public byte SystemStatusFlag;
            public int BatteryLifeTime;
            public int BatteryFullLifeTime;
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS lpSystemPowerStatus);

        [Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IAudioEndpointVolume
        {
            int RegisterControlChangeNotify(IntPtr pNotify);
            int UnregisterControlChangeNotify(IntPtr pNotify);
            int GetChannelCount(out uint pnChannelCount);
            int SetMasterVolumeLevel(float fLevelDB, ref Guid pguidEventContext);
            int SetMasterVolumeLevelScalar(float fLevel, ref Guid pguidEventContext);
            int GetMasterVolumeLevel(out float pfLevelDB);
            int GetMasterVolumeLevelScalar(out float pfLevel);
            int SetChannelVolumeLevel(uint nChannel, float fLevelDB, ref Guid pguidEventContext);
            int SetChannelVolumeLevelScalar(uint nChannel, float fLevel, ref Guid pguidEventContext);
            int GetChannelVolumeLevel(uint nChannel, out float pfLevelDB);
            int GetChannelVolumeLevelScalar(uint nChannel, out float pfLevel);
            int SetMute([MarshalAs(UnmanagedType.Bool)] bool bMute, ref Guid pguidEventContext);
            int GetMute([MarshalAs(UnmanagedType.Bool)] out bool pbMute);
        }

        [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IMMDevice
        {
            int Activate(ref Guid id, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object interfacePointer);
        }

        [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IMMDeviceEnumerator
        {
            int EnumAudioEndpoints(int dataFlow, int dwStateMask, out IntPtr ppDevices);
            int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppEndpoint);
        }

        [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
        class MMDeviceEnumeratorComObject { }

        static IAudioEndpointVolume GetDefaultAudioVolume()
        {
            var enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumeratorComObject());
            IMMDevice device;
            int hr = enumerator.GetDefaultAudioEndpoint(0, 1, out device);
            if (hr != 0 || device == null) return null;
            Guid iid = typeof(IAudioEndpointVolume).GUID;
            object obj;
            hr = device.Activate(ref iid, 23, IntPtr.Zero, out obj);
            if (hr != 0 || obj == null) return null;
            return (IAudioEndpointVolume)obj;
        }

        const int ENUM_CURRENT_SETTINGS = -1;
        const int CDS_UPDATEREGISTRY = 0x00000001;
        const int CDS_SET_PRIMARY = 0x00000010;
        const int CDS_NORESET = 0x10000000;
        const int DISP_CHANGE_SUCCESSFUL = 0;
        const int DM_POSITION = 0x00000020;
        const int DM_DISPLAYORIENTATION = 0x00000080;
        const int DM_PELSWIDTH = 0x00080000;
        const int DM_PELSHEIGHT = 0x00100000;
        const int DM_DISPLAYFREQUENCY = 0x00400000;

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
        struct DEVMODE
        {
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
            public string dmDeviceName;
            public ushort dmSpecVersion;
            public ushort dmDriverVersion;
            public ushort dmSize;
            public ushort dmDriverExtra;
            public int dmFields;
            public int dmPositionX;
            public int dmPositionY;
            public int dmDisplayOrientation;
            public int dmDisplayFixedOutput;
            public short dmColor;
            public short dmDuplex;
            public short dmYResolution;
            public short dmTTOption;
            public short dmCollate;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
            public string dmFormName;
            public ushort dmLogPixels;
            public int dmBitsPerPel;
            public int dmPelsWidth;
            public int dmPelsHeight;
            public int dmDisplayFlags;
            public int dmDisplayFrequency;
            public int dmICMMethod;
            public int dmICMIntent;
            public int dmMediaType;
            public int dmDitherType;
            public int dmReserved1;
            public int dmReserved2;
            public int dmPanningWidth;
            public int dmPanningHeight;
        }

        [DllImport("user32.dll", CharSet = CharSet.Ansi)]
        static extern bool EnumDisplaySettingsEx(string lpszDeviceName, int iModeNum, ref DEVMODE lpDevMode, uint dwFlags);

        [DllImport("user32.dll", CharSet = CharSet.Ansi)]
        static extern int ChangeDisplaySettingsEx(string lpszDeviceName, ref DEVMODE lpDevMode, IntPtr hwnd, uint dwflags, IntPtr lParam);

        [DllImport("user32.dll", CharSet = CharSet.Ansi)]
        static extern int ChangeDisplaySettingsEx(string lpszDeviceName, IntPtr lpDevMode, IntPtr hwnd, uint dwflags, IntPtr lParam);

        class DisplayEntry
        {
            public int Index;
            public IntPtr HMonitor;
            public string DeviceName;
            public string FriendlyName;
            public int OriginX;
            public int OriginY;
            public int Width;
            public int Height;
            public int RefreshRateHz;
            public List<int> AvailableRefreshRates;
            public int RotationDegrees;
            public bool IsPrimary;
            public bool SupportsDDC;
            public int Brightness;
            public int Contrast;
        }

        static int OrientationToDegrees(int dmOrientation)
        {
            switch (dmOrientation)
            {
                case 1: return 90;
                case 2: return 180;
                case 3: return 270;
                default: return 0;
            }
        }

        static int DegreesToOrientation(int deg)
        {
            switch (deg)
            {
                case 90: return 1;
                case 180: return 2;
                case 270: return 3;
                default: return 0;
            }
        }

        static List<int> QueryRefreshRates(string deviceName, int curW, int curH, int curHz)
        {
            var set = new SortedSet<int>();
            if (curHz > 0) set.Add(curHz);
            var dm = new DEVMODE();
            dm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
            int modeIdx = 0;
            while (EnumDisplaySettingsEx(deviceName, modeIdx++, ref dm, 0))
            {
                if (dm.dmPelsWidth == curW && dm.dmPelsHeight == curH && dm.dmDisplayFrequency > 0)
                {
                    set.Add(dm.dmDisplayFrequency);
                }
            }
            return new List<int>(set);
        }

        static List<DisplayEntry> EnumerateDisplays(bool queryDDC)
        {
            var list = new List<DisplayEntry>();
            int idx = 0;
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (IntPtr hMon, IntPtr hdc, ref RECT rect, IntPtr data) =>
            {
                var mi = new MONITORINFOEX();
                mi.cbSize = Marshal.SizeOf(typeof(MONITORINFOEX));
                if (GetMonitorInfo(hMon, ref mi))
                {
                    var entry = new DisplayEntry
                    {
                        Index = idx++,
                        HMonitor = hMon,
                        DeviceName = mi.szDevice,
                        FriendlyName = "Display " + idx,
                        OriginX = rect.left,
                        OriginY = rect.top,
                        Width = rect.right - rect.left,
                        Height = rect.bottom - rect.top,
                        RefreshRateHz = 60,
                        AvailableRefreshRates = new List<int>(),
                        RotationDegrees = 0,
                        IsPrimary = (mi.dwFlags & 1) != 0,
                        SupportsDDC = false,
                        Brightness = 75,
                        Contrast = 50
                    };

                    var curDm = new DEVMODE();
                    curDm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
                    if (EnumDisplaySettingsEx(mi.szDevice, ENUM_CURRENT_SETTINGS, ref curDm, 0))
                    {
                        entry.OriginX = curDm.dmPositionX;
                        entry.OriginY = curDm.dmPositionY;
                        entry.RefreshRateHz = curDm.dmDisplayFrequency > 0 ? curDm.dmDisplayFrequency : 60;
                        entry.RotationDegrees = OrientationToDegrees(curDm.dmDisplayOrientation);
                        entry.AvailableRefreshRates = QueryRefreshRates(mi.szDevice, curDm.dmPelsWidth, curDm.dmPelsHeight, entry.RefreshRateHz);
                    }

                    if (queryDDC)
                    {
                        uint count = 0;
                        if (GetNumberOfPhysicalMonitorsFromHMONITOR(hMon, out count) && count > 0)
                        {
                            var phys = new PHYSICAL_MONITOR[count];
                            if (GetPhysicalMonitorsFromHMONITOR(hMon, count, phys))
                            {
                                string desc = (phys[0].szPhysicalMonitorDescription ?? "").Trim();
                                if (!string.IsNullOrEmpty(desc)) entry.FriendlyName = desc;

                                uint minB, curB, maxB;
                                if (GetMonitorBrightness(phys[0].hPhysicalMonitor, out minB, out curB, out maxB) && maxB > minB)
                                {
                                    entry.SupportsDDC = true;
                                    entry.Brightness = (int)Math.Round(100.0 * (curB - minB) / (maxB - minB));
                                }
                                uint minC, curC, maxC;
                                if (GetMonitorContrast(phys[0].hPhysicalMonitor, out minC, out curC, out maxC) && maxC > minC)
                                {
                                    entry.Contrast = (int)Math.Round(100.0 * (curC - minC) / (maxC - minC));
                                }
                                DestroyPhysicalMonitors(count, phys);
                            }
                        }
                    }
                    list.Add(entry);
                }
                return true;
            }, IntPtr.Zero);
            return list;
        }

        static string EscapeJson(string s)
        {
            if (s == null) return "";
            return s.Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("\r", "").Replace("\n", " ");
        }

        static int Main(string[] args)
        {
            Console.OutputEncoding = Encoding.UTF8;
            if (args.Length == 0)
            {
                Console.WriteLine("{\"error\":\"missing_command\"}");
                return 1;
            }

            string cmd = args[0].ToLowerInvariant();
            try
            {
                if (cmd == "list")
                {
                    var displays = EnumerateDisplays(true);
                    var sb = new StringBuilder();
                    sb.Append("[");
                    for (int i = 0; i < displays.Count; i++)
                    {
                        var d = displays[i];
                        if (i > 0) sb.Append(",");
                        sb.Append("{");
                        string ratesJson = "[" + string.Join(",", d.AvailableRefreshRates) + "]";
                        sb.AppendFormat(CultureInfo.InvariantCulture,
                            "\"index\":{0},\"deviceName\":\"{1}\",\"name\":\"{2}\",\"originX\":{3},\"originY\":{4},\"width\":{5},\"height\":{6},\"refreshRateHz\":{7},\"availableRefreshRates\":{8},\"rotationDegrees\":{9},\"isPrimary\":{10},\"supportsDDC\":{11},\"brightness\":{12},\"contrast\":{13}",
                            d.Index, EscapeJson(d.DeviceName), EscapeJson(d.FriendlyName),
                            d.OriginX, d.OriginY, d.Width, d.Height, d.RefreshRateHz, ratesJson, d.RotationDegrees,
                            d.IsPrimary ? "true" : "false",
                            d.SupportsDDC ? "true" : "false", d.Brightness, d.Contrast);
                        sb.Append("}");
                    }
                    sb.Append("]");
                    Console.WriteLine(sb.ToString());
                    return 0;
                }
                else if (cmd == "set-brightness" && args.Length >= 3)
                {
                    int targetIdx = int.Parse(args[1], CultureInfo.InvariantCulture);
                    int percent = Math.Max(0, Math.Min(100, int.Parse(args[2], CultureInfo.InvariantCulture)));
                    var displays = EnumerateDisplays(false);
                    if (targetIdx < 0 || targetIdx >= displays.Count) return 2;

                    uint count = 0;
                    if (GetNumberOfPhysicalMonitorsFromHMONITOR(displays[targetIdx].HMonitor, out count) && count > 0)
                    {
                        var phys = new PHYSICAL_MONITOR[count];
                        if (GetPhysicalMonitorsFromHMONITOR(displays[targetIdx].HMonitor, count, phys))
                        {
                            uint minB, curB, maxB;
                            if (GetMonitorBrightness(phys[0].hPhysicalMonitor, out minB, out curB, out maxB) && maxB > minB)
                            {
                                uint val = minB + (uint)Math.Round((maxB - minB) * (percent / 100.0));
                                SetMonitorBrightness(phys[0].hPhysicalMonitor, val);
                            }
                            DestroyPhysicalMonitors(count, phys);
                        }
                    }
                    Console.WriteLine("{\"ok\":true}");
                    return 0;
                }
                else if (cmd == "set-contrast" && args.Length >= 3)
                {
                    int targetIdx = int.Parse(args[1], CultureInfo.InvariantCulture);
                    int percent = Math.Max(0, Math.Min(100, int.Parse(args[2], CultureInfo.InvariantCulture)));
                    var displays = EnumerateDisplays(false);
                    if (targetIdx < 0 || targetIdx >= displays.Count) return 2;

                    uint count = 0;
                    if (GetNumberOfPhysicalMonitorsFromHMONITOR(displays[targetIdx].HMonitor, out count) && count > 0)
                    {
                        var phys = new PHYSICAL_MONITOR[count];
                        if (GetPhysicalMonitorsFromHMONITOR(displays[targetIdx].HMonitor, count, phys))
                        {
                            uint minC, curC, maxC;
                            if (GetMonitorContrast(phys[0].hPhysicalMonitor, out minC, out curC, out maxC) && maxC > minC)
                            {
                                uint val = minC + (uint)Math.Round((maxC - minC) * (percent / 100.0));
                                SetMonitorContrast(phys[0].hPhysicalMonitor, val);
                            }
                            DestroyPhysicalMonitors(count, phys);
                        }
                    }
                    Console.WriteLine("{\"ok\":true}");
                    return 0;
                }
                else if (cmd == "set-gamma" && args.Length >= 7)
                {
                    string dev = args[1];
                    double strength = Clamp(double.Parse(args[2], CultureInfo.InvariantCulture), 0.0, 1.0);
                    double overallDim = Clamp(double.Parse(args[3], CultureInfo.InvariantCulture), 0.0, 0.50);
                    double clarity = Clamp(double.Parse(args[4], CultureInfo.InvariantCulture), 0.0, 1.0);
                    double threshold = Clamp(double.Parse(args[5], CultureInfo.InvariantCulture), 0.45, 0.90);
                    double warmth = Clamp(double.Parse(args[6], CultureInfo.InvariantCulture), -1.0, 1.0);

                    bool ok = ApplyGamma(dev, strength, overallDim, clarity, threshold, warmth);
                    Console.WriteLine(ok ? "{\"ok\":true}" : "{\"ok\":false}");
                    return ok ? 0 : 3;
                }
                else if (cmd == "reset-gamma" && args.Length >= 2)
                {
                    string dev = args[1];
                    bool ok = ApplyGamma(dev, 0.0, 0.0, 0.0, 0.72, 0.0);
                    Console.WriteLine(ok ? "{\"ok\":true}" : "{\"ok\":false}");
                    return ok ? 0 : 3;
                }
                else if (cmd == "set-rotation" && args.Length >= 3)
                {
                    string dev = args[1];
                    int targetDeg = int.Parse(args[2], CultureInfo.InvariantCulture);
                    int targetOri = DegreesToOrientation(targetDeg);
                    var dm = new DEVMODE();
                    dm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
                    if (!EnumDisplaySettingsEx(dev, ENUM_CURRENT_SETTINGS, ref dm, 0))
                    {
                        Console.WriteLine("{\"ok\":false}");
                        return 3;
                    }
                    bool wasPortrait = (dm.dmDisplayOrientation == 1 || dm.dmDisplayOrientation == 3);
                    bool willBePortrait = (targetOri == 1 || targetOri == 3);
                    if (wasPortrait != willBePortrait)
                    {
                        int tmp = dm.dmPelsWidth;
                        dm.dmPelsWidth = dm.dmPelsHeight;
                        dm.dmPelsHeight = tmp;
                    }
                    dm.dmDisplayOrientation = targetOri;
                    dm.dmFields = DM_DISPLAYORIENTATION | DM_PELSWIDTH | DM_PELSHEIGHT;
                    int res = ChangeDisplaySettingsEx(dev, ref dm, IntPtr.Zero, CDS_UPDATEREGISTRY, IntPtr.Zero);
                    Console.WriteLine(res == DISP_CHANGE_SUCCESSFUL ? "{\"ok\":true}" : "{\"ok\":false}");
                    return res == DISP_CHANGE_SUCCESSFUL ? 0 : 3;
                }
                else if (cmd == "set-refresh-rate" && args.Length >= 3)
                {
                    string dev = args[1];
                    int targetHz = int.Parse(args[2], CultureInfo.InvariantCulture);
                    var dm = new DEVMODE();
                    dm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
                    if (!EnumDisplaySettingsEx(dev, ENUM_CURRENT_SETTINGS, ref dm, 0))
                    {
                        Console.WriteLine("{\"ok\":false}");
                        return 3;
                    }
                    dm.dmDisplayFrequency = targetHz;
                    dm.dmFields = DM_DISPLAYFREQUENCY;
                    int res = ChangeDisplaySettingsEx(dev, ref dm, IntPtr.Zero, CDS_UPDATEREGISTRY, IntPtr.Zero);
                    Console.WriteLine(res == DISP_CHANGE_SUCCESSFUL ? "{\"ok\":true}" : "{\"ok\":false}");
                    return res == DISP_CHANGE_SUCCESSFUL ? 0 : 3;
                }
                else if (cmd == "arrange" && args.Length >= 4)
                {
                    string targetDev = args[1];
                    string anchorDev = args[2];
                    string side = args[3].ToLowerInvariant();
                    var targetDm = new DEVMODE();
                    targetDm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
                    var anchorDm = new DEVMODE();
                    anchorDm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
                    if (!EnumDisplaySettingsEx(targetDev, ENUM_CURRENT_SETTINGS, ref targetDm, 0) ||
                        !EnumDisplaySettingsEx(anchorDev, ENUM_CURRENT_SETTINGS, ref anchorDm, 0))
                    {
                        Console.WriteLine("{\"ok\":false}");
                        return 3;
                    }
                    int nx = targetDm.dmPositionX;
                    int ny = targetDm.dmPositionY;
                    if (side == "left")
                    {
                        nx = anchorDm.dmPositionX - targetDm.dmPelsWidth;
                        ny = anchorDm.dmPositionY + (anchorDm.dmPelsHeight - targetDm.dmPelsHeight) / 2;
                    }
                    else if (side == "right")
                    {
                        nx = anchorDm.dmPositionX + anchorDm.dmPelsWidth;
                        ny = anchorDm.dmPositionY + (anchorDm.dmPelsHeight - targetDm.dmPelsHeight) / 2;
                    }
                    else if (side == "top")
                    {
                        nx = anchorDm.dmPositionX + (anchorDm.dmPelsWidth - targetDm.dmPelsWidth) / 2;
                        ny = anchorDm.dmPositionY - targetDm.dmPelsHeight;
                    }
                    else if (side == "bottom")
                    {
                        nx = anchorDm.dmPositionX + (anchorDm.dmPelsWidth - targetDm.dmPelsWidth) / 2;
                        ny = anchorDm.dmPositionY + anchorDm.dmPelsHeight;
                    }
                    targetDm.dmPositionX = nx;
                    targetDm.dmPositionY = ny;
                    targetDm.dmFields = DM_POSITION;
                    ChangeDisplaySettingsEx(targetDev, ref targetDm, IntPtr.Zero, CDS_UPDATEREGISTRY | CDS_NORESET, IntPtr.Zero);
                    int commit = ChangeDisplaySettingsEx(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero);
                    Console.WriteLine(commit == DISP_CHANGE_SUCCESSFUL ? "{\"ok\":true}" : "{\"ok\":false}");
                    return commit == DISP_CHANGE_SUCCESSFUL ? 0 : 3;
                }
                else if (cmd == "set-primary" && args.Length >= 2)
                {
                    string targetDev = args[1];
                    var displays = EnumerateDisplays(false);
                    var targetDm = new DEVMODE();
                    targetDm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
                    if (!EnumDisplaySettingsEx(targetDev, ENUM_CURRENT_SETTINGS, ref targetDm, 0))
                    {
                        Console.WriteLine("{\"ok\":false}");
                        return 3;
                    }
                    int dx = -targetDm.dmPositionX;
                    int dy = -targetDm.dmPositionY;
                    foreach (var d in displays)
                    {
                        var dm = new DEVMODE();
                        dm.dmSize = (ushort)Marshal.SizeOf(typeof(DEVMODE));
                        if (!EnumDisplaySettingsEx(d.DeviceName, ENUM_CURRENT_SETTINGS, ref dm, 0)) continue;
                        dm.dmPositionX += dx;
                        dm.dmPositionY += dy;
                        dm.dmFields = DM_POSITION;
                        uint flags = (uint)(CDS_UPDATEREGISTRY | CDS_NORESET);
                        if (string.Equals(d.DeviceName, targetDev, StringComparison.OrdinalIgnoreCase))
                        {
                            dm.dmPositionX = 0;
                            dm.dmPositionY = 0;
                            flags |= CDS_SET_PRIMARY;
                        }
                        ChangeDisplaySettingsEx(d.DeviceName, ref dm, IntPtr.Zero, flags, IntPtr.Zero);
                    }
                    int commit = ChangeDisplaySettingsEx(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero);
                    Console.WriteLine(commit == DISP_CHANGE_SUCCESSFUL ? "{\"ok\":true}" : "{\"ok\":false}");
                    return commit == DISP_CHANGE_SUCCESSFUL ? 0 : 3;
                }
                else if (cmd == "frontmost-app")
                {
                    IntPtr hwnd = GetForegroundWindow();
                    string procName = "";
                    if (hwnd != IntPtr.Zero)
                    {
                        uint pid = 0;
                        GetWindowThreadProcessId(hwnd, out pid);
                        if (pid != 0)
                        {
                            try { procName = Process.GetProcessById((int)pid).ProcessName; } catch { }
                        }
                    }
                    Console.WriteLine("{\"processName\":\"" + EscapeJson(procName) + "\"}");
                    return 0;
                }
                else if (cmd == "get-volume")
                {
                    int vol = 50;
                    bool muted = false;
                    try
                    {
                        var ep = GetDefaultAudioVolume();
                        if (ep != null)
                        {
                            float scalar;
                            if (ep.GetMasterVolumeLevelScalar(out scalar) == 0)
                            {
                                vol = (int)Math.Round(Clamp(scalar, 0.0, 1.0) * 100.0);
                            }
                            bool m;
                            if (ep.GetMute(out m) == 0) muted = m;
                        }
                    }
                    catch { }
                    Console.WriteLine(string.Format(CultureInfo.InvariantCulture,
                        "{{\"volume\":{0},\"muted\":{1}}}", vol, muted ? "true" : "false"));
                    return 0;
                }
                else if (cmd == "set-volume" && args.Length >= 2)
                {
                    int pct = Math.Max(0, Math.Min(100, int.Parse(args[1], CultureInfo.InvariantCulture)));
                    bool ok = false;
                    try
                    {
                        var ep = GetDefaultAudioVolume();
                        if (ep != null)
                        {
                            Guid ctx = Guid.Empty;
                            ok = (ep.SetMasterVolumeLevelScalar((float)(pct / 100.0), ref ctx) == 0);
                            // M6: Ses açıldığında sessiz kipten de çıkılır (kaydırıcı hareket edip ses gelmeme sorunu)
                            if (ok && pct > 0) { Guid ctx2 = Guid.Empty; ep.SetMute(false, ref ctx2); }
                        }
                    }
                    catch { }
                    Console.WriteLine(ok ? "{\"ok\":true}" : "{\"ok\":false}");
                    return ok ? 0 : 3;
                }
                else if (cmd == "media-key" && args.Length >= 2)
                {
                    string action = args[1].ToLowerInvariant();
                    byte vk = 0;
                    if (action == "playpause") vk = 0xB3;
                    else if (action == "next") vk = 0xB0;
                    else if (action == "prev") vk = 0xB1;
                    else if (action == "mute") vk = 0xAD;
                    else if (action == "volup") vk = 0xAF;
                    else if (action == "voldown") vk = 0xAE;
                    if (vk == 0)
                    {
                        Console.WriteLine("{\"ok\":false}");
                        return 2;
                    }
                    keybd_event(vk, 0, 0, UIntPtr.Zero);
                    keybd_event(vk, 0, 2, UIntPtr.Zero);
                    Console.WriteLine("{\"ok\":true}");
                    return 0;
                }
                else if (cmd == "system-health")
                {
                    SYSTEM_POWER_STATUS ps;
                    bool hasBattery = false;
                    int batteryPercent = -1;
                    bool isCharging = false;
                    if (GetSystemPowerStatus(out ps))
                    {
                        hasBattery = (ps.BatteryFlag & 128) == 0 && ps.BatteryLifePercent <= 100;
                        if (hasBattery)
                        {
                            batteryPercent = ps.BatteryLifePercent;
                            isCharging = (ps.ACLineStatus == 1) || ((ps.BatteryFlag & 8) != 0);
                        }
                    }
                    double thermalC = 0.0;
                    string thermalSrc = "";
                    bool thermalOk = TryReadAcpiThermalZone(out thermalC, out thermalSrc);
                    string pctJson = (hasBattery && batteryPercent >= 0) ? batteryPercent.ToString(CultureInfo.InvariantCulture) : "null";
                    string thmJson = thermalOk ? Math.Round(thermalC, 1).ToString("0.0", CultureInfo.InvariantCulture) : "null";
                    Console.WriteLine(string.Format(CultureInfo.InvariantCulture,
                        "{{\"hasBattery\":{0},\"batteryPercent\":{1},\"isCharging\":{2},\"thermalAvailable\":{3},\"thermalCelsius\":{4},\"thermalSource\":\"{5}\"}}",
                        hasBattery ? "true" : "false", pctJson, isCharging ? "true" : "false",
                        thermalOk ? "true" : "false", thmJson, EscapeJson(thermalSrc)));
                    return 0;
                }
                else if (cmd == "render-status")
                {
                    var dedicated = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
                    {
                        { "aerender", "After Effects Render" },
                        { "adobe media encoder", "Media Encoder" },
                        { "ffmpeg", "FFmpeg" },
                        { "handbrakecli", "HandBrake" }
                    };
                    var interactive = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
                    {
                        { "afterfx", "After Effects" },
                        { "adobe premiere pro", "Premiere Pro" },
                        { "resolve", "DaVinci Resolve" },
                        { "blender", "Blender" },
                        { "capcut", "CapCut" }
                    };
                    var pctRegex = new Regex(@"\b(100|[1-9]?[0-9])\s*%", RegexOptions.Compiled);
                    string foundApp = "";
                    string foundProc = "";
                    int foundPct = -1;
                    bool isDedicated = false;
                    bool active = false;

                    foreach (var p in Process.GetProcesses())
                    {
                        try
                        {
                            string pn = p.ProcessName ?? "";
                            if (dedicated.ContainsKey(pn))
                            {
                                active = true;
                                isDedicated = true;
                                foundApp = dedicated[pn];
                                foundProc = pn;
                                string title = "";
                                try { title = p.MainWindowTitle ?? ""; } catch { }
                                var m = pctRegex.Match(title);
                                if (m.Success)
                                {
                                    int v;
                                    if (int.TryParse(m.Groups[1].Value, out v) && v >= 0 && v <= 100) foundPct = v;
                                }
                                break;
                            }
                            if (!active && interactive.ContainsKey(pn))
                            {
                                string title = "";
                                try { title = p.MainWindowTitle ?? ""; } catch { }
                                var m = pctRegex.Match(title);
                                if (m.Success)
                                {
                                    int v;
                                    if (int.TryParse(m.Groups[1].Value, out v) && v >= 0 && v <= 100)
                                    {
                                        active = true;
                                        foundApp = interactive[pn];
                                        foundProc = pn;
                                        foundPct = v;
                                    }
                                }
                            }
                        }
                        catch { }
                        finally { try { p.Dispose(); } catch { } }
                    }
                    string pctJson = foundPct >= 0 ? foundPct.ToString(CultureInfo.InvariantCulture) : "null";
                    Console.WriteLine(string.Format(CultureInfo.InvariantCulture,
                        "{{\"active\":{0},\"appName\":\"{1}\",\"processName\":\"{2}\",\"progressPercent\":{3},\"dedicated\":{4}}}",
                        active ? "true" : "false", EscapeJson(foundApp), EscapeJson(foundProc), pctJson, isDedicated ? "true" : "false"));
                    return 0;
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine("{\"error\":\"" + EscapeJson(ex.Message) + "\"}");
                return 1;
            }
            return 1;
        }

        static bool TryReadAcpiThermalZone(out double maxCelsius, out string sourceLabel)
        {
            maxCelsius = 0.0;
            sourceLabel = "";
            bool found = false;

            // 1. Standart kullanıcı yetkisiyle erişilebilen ACPI Termal Bölge sayaçları (Kelvin)
            try
            {
                using (var searcher = new ManagementObjectSearcher(@"root\CIMV2", "SELECT Temperature FROM Win32_PerfFormattedData_Counters_ThermalZoneInformation"))
                {
                    foreach (ManagementObject obj in searcher.Get())
                    {
                        using (obj)
                        {
                            object raw = obj["Temperature"];
                            if (raw == null) continue;
                            double kelvin = Convert.ToDouble(raw, CultureInfo.InvariantCulture);
                            double c = kelvin - 273.15;
                            if (c >= 15.0 && c <= 125.0)
                            {
                                if (!found || c > maxCelsius) maxCelsius = c;
                                found = true;
                            }
                        }
                    }
                }
                if (found)
                {
                    sourceLabel = "ACPI Thermal Zone";
                    return true;
                }
            }
            catch { }

            // 2. Yedek: root\WMI MSAcpi_ThermalZoneTemperature (0.1 Kelvin)
            try
            {
                using (var searcher = new ManagementObjectSearcher(@"root\WMI", "SELECT CurrentTemperature FROM MSAcpi_ThermalZoneTemperature"))
                {
                    foreach (ManagementObject obj in searcher.Get())
                    {
                        using (obj)
                        {
                            object raw = obj["CurrentTemperature"];
                            if (raw == null) continue;
                            double tenthKelvin = Convert.ToDouble(raw, CultureInfo.InvariantCulture);
                            double c = (tenthKelvin / 10.0) - 273.15;
                            if (c >= 15.0 && c <= 125.0)
                            {
                                if (!found || c > maxCelsius) maxCelsius = c;
                                found = true;
                            }
                        }
                    }
                }
                if (found)
                {
                    sourceLabel = "ACPI Thermal Zone";
                    return true;
                }
            }
            catch { }

            return false;
        }

        static double Clamp(double v, double lo, double hi)
        {
            return v < lo ? lo : (v > hi ? hi : v);
        }

        static bool ApplyGamma(string deviceName, double strength, double overallDim, double clarity, double threshold, double warmth)
        {
            IntPtr hdc = CreateDC("DISPLAY", deviceName, null, IntPtr.Zero);
            if (hdc == IntPtr.Zero) return false;
            try
            {
                var ramp = new RAMP
                {
                    Red = new ushort[256],
                    Green = new ushort[256],
                    Blue = new ushort[256]
                };

                double maxReduction = 0.48 * strength;
                double dimScale = 1.0 - overallDim;
                double prevR = 0.0, prevG = 0.0, prevB = 0.0;

                for (int i = 0; i < 256; i++)
                {
                    double x = i / 255.0;
                    // Stage 1: Clarity S-curve (sharper dark text & edges)
                    double c = x;
                    if (clarity > 0.001)
                    {
                        double sCurve = x * x * (3.0 - 2.0 * x);
                        double blend = 0.42 * clarity;
                        c = x * (1.0 - blend) + sCurve * blend;
                    }

                    // Stage 2: Smoothstep Highlight Roll-Off
                    double h = c;
                    double t = 0.0;
                    if (strength > 0.001 && c > threshold)
                    {
                        t = Clamp((c - threshold) / Math.Max(0.05, 1.0 - threshold), 0.0, 1.0);
                        double smooth = t * t * (3.0 - 2.0 * t);
                        h = c * (1.0 - maxReduction * smooth);
                    }

                    // Stage 3: Overall Dimming
                    double baseVal = h * dimScale;

                    // Stage 4: Highlight White Tint
                    double r = baseVal, g = baseVal, b = baseVal;
                    if (Math.Abs(warmth) > 0.01 && t > 0.0)
                    {
                        double wFactor = t * t * warmth;
                        if (wFactor > 0)
                        {
                            g *= (1.0 - 0.045 * wFactor);
                            b *= (1.0 - 0.13 * wFactor);
                        }
                        else
                        {
                            double cool = -wFactor;
                            r *= (1.0 - 0.07 * cool);
                            g *= (1.0 - 0.02 * cool);
                        }
                    }

                    // Enforce monotonic non-decreasing LUT
                    r = Math.Max(prevR, Clamp(r, 0.0, 1.0));
                    g = Math.Max(prevG, Clamp(g, 0.0, 1.0));
                    b = Math.Max(prevB, Clamp(b, 0.0, 1.0));
                    prevR = r; prevG = g; prevB = b;

                    ramp.Red[i] = (ushort)Math.Round(r * 65535.0);
                    ramp.Green[i] = (ushort)Math.Round(g * 65535.0);
                    ramp.Blue[i] = (ushort)Math.Round(b * 65535.0);
                }

                return SetDeviceGammaRamp(hdc, ref ramp);
            }
            finally
            {
                DeleteDC(hdc);
            }
        }
    }
}
