using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text;

namespace MonitorStudyoHelper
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

        class DisplayEntry
        {
            public int Index;
            public IntPtr HMonitor;
            public string DeviceName;
            public string FriendlyName;
            public int Width;
            public int Height;
            public bool IsPrimary;
            public bool SupportsDDC;
            public int Brightness;
            public int Contrast;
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
                        Width = rect.right - rect.left,
                        Height = rect.bottom - rect.top,
                        IsPrimary = (mi.dwFlags & 1) != 0,
                        SupportsDDC = false,
                        Brightness = 75,
                        Contrast = 50
                    };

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
                        sb.AppendFormat(CultureInfo.InvariantCulture,
                            "\"index\":{0},\"deviceName\":\"{1}\",\"name\":\"{2}\",\"width\":{3},\"height\":{4},\"isPrimary\":{5},\"supportsDDC\":{6},\"brightness\":{7},\"contrast\":{8}",
                            d.Index, EscapeJson(d.DeviceName), EscapeJson(d.FriendlyName),
                            d.Width, d.Height, d.IsPrimary ? "true" : "false",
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
            }
            catch (Exception ex)
            {
                Console.WriteLine("{\"error\":\"" + EscapeJson(ex.Message) + "\"}");
                return 1;
            }
            return 1;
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
