using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace NvBridgePlugin {
    // --- Shared Hardware Monitor Engine (Singleton) ---
    public static class HardwareEngine {
        // --- Win32 API ---
        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Auto)]
        static extern IntPtr LoadLibrary(string lpFileName);

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool FreeLibrary(IntPtr hModule);

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern IntPtr GetProcAddress(IntPtr hModule, string lpProcName);

        [DllImport("user32.dll")]
        static extern IntPtr GetForegroundWindow();

        [DllImport("user32.dll")]
        static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

        // --- NVML ---
        [DllImport("nvml.dll", EntryPoint = "nvmlInit_v2")]
        static extern int NvmlInit();

        [DllImport("nvml.dll", EntryPoint = "nvmlShutdown")]
        static extern int NvmlShutdown();

        [DllImport("nvml.dll", EntryPoint = "nvmlDeviceGetHandleByIndex_v2")]
        static extern int NvmlGetHandle(uint index, out IntPtr handle);

        [DllImport("nvml.dll", EntryPoint = "nvmlDeviceGetTemperature")]
        static extern int NvmlGetTemp(IntPtr handle, uint sensorType, out uint temp);

        [DllImport("nvml.dll", EntryPoint = "nvmlDeviceGetName")]
        static extern int NvmlGetName(IntPtr handle, byte[] name, uint length);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, EntryPoint = "RegOpenKeyExW")]
        static extern int RegOpenKeyEx(IntPtr hKey, string lpSubKey, uint ulOptions, int samDesired, out IntPtr phkResult);

        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, EntryPoint = "RegQueryValueExW")]
        static extern int RegQueryValueEx(IntPtr hKey, string lpValueName, IntPtr lpReserved, out uint lpType, StringBuilder lpData, ref uint lpcbData);

        [DllImport("advapi32.dll", EntryPoint = "RegCloseKey")]
        static extern int RegCloseKey(IntPtr hKey);

        [StructLayout(LayoutKind.Sequential)]
        struct NvmlMemory {
            public ulong total;
            public ulong free;
            public ulong used;
        }

        [DllImport("nvml.dll", EntryPoint = "nvmlDeviceGetMemoryInfo")]
        static extern int NvmlGetMemory(IntPtr handle, out NvmlMemory mem);

        [StructLayout(LayoutKind.Sequential)]
        struct NvmlUtilization {
            public uint gpu;
            public uint memory;
        }

        [DllImport("nvml.dll", EntryPoint = "nvmlDeviceGetUtilizationRates")]
        static extern int NvmlGetUtilization(IntPtr handle, out NvmlUtilization util);

        // --- FrameView SDK ---
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        delegate IntPtr FvQueryInterfaceDelegate(uint index);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        delegate int FvInitDelegate(IntPtr module, IntPtr queryInterface);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        delegate int FvShutdownDelegate();

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        delegate int FvCreateSessionDelegate(out IntPtr session);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        delegate int FvStartSessionDelegate(IntPtr session);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        delegate int FvEnableMetricsDelegate(IntPtr session, uint[] metrics, uint count);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        delegate int FvSampleDataDelegate(IntPtr session, int flags);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        delegate int FvReadDataDelegate(IntPtr session, ref Samples samples, uint count);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        delegate int FvStopSessionDelegate(IntPtr session);

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        delegate int FvDestroySessionDelegate(IntPtr session);

        [StructLayout(LayoutKind.Sequential)]
        struct Samples {
            public uint version;
            public uint type;
            public IntPtr mNumSamples;
            public IntPtr mData;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct BaseMetric_v1 {
            public uint baseversion;
            public uint pad1;
            public ulong mTimestamp;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct CPUPkgTemp_v1 {
            public BaseMetric_v1 baseMetric;
            public uint version;
            public uint pad2;
            public double mCPUPkgTemp;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct FPS_v1 {
            public uint version;
            public uint pad1;
            public ulong PID;
            public ulong SwapChain;
            public double AvgFPS;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct AvgFPS_v1 {
            public BaseMetric_v1 baseMetric;
            public uint version;
            public uint pad2;
            public FPS_v1 mFPS;
        }

        const uint eAvgFPS = 0x6C4B1348;
        const uint eCPUPkgTemp = 0xB0CCC37A;

        static bool nvmlInitialized = false;
        static IntPtr nvmlDevice = IntPtr.Zero;
        static long nextNvmlRetryTicks = 0;

        static bool fvInitialized = false;
        static IntPtr fvModule = IntPtr.Zero;
        static IntPtr fvSession = IntPtr.Zero;
        static long nextFvRetryTicks = 0;
        static FvSampleDataDelegate? fvSampleData;
        static FvReadDataDelegate? fvReadData;
        static FvStopSessionDelegate? fvStopSession;
        static FvDestroySessionDelegate? fvDestroySession;
        static FvShutdownDelegate? fvShutdown;

        static Thread? workerThread;
        static volatile bool isRunning = false;
        static int refCount = 0;
        static readonly object lockObj = new object();
        static readonly object nativeLifecycleLock = new object();
        static readonly ManualResetEventSlim stopEvent = new ManualResetEventSlim(false);
        static CancellationTokenSource? lhmCts;
        static long nextLhmProbeTicks = 0;
        static uint lastFgPid = 0;
        static bool lastFgIsNonGame = true;
        static readonly HttpClient lhmClient = new HttpClient { Timeout = TimeSpan.FromMilliseconds(350) };

        public static bool IsWorkerAlive => workerThread?.IsAlive ?? false;

        static string CollapseWhitespace(string input) {
            if (string.IsNullOrWhiteSpace(input)) return "";
            var sb = new StringBuilder(input.Length);
            bool prevSpace = false;
            foreach (char ch in input) {
                if (char.IsWhiteSpace(ch)) {
                    if (sb.Length > 0 && !prevSpace) {
                        sb.Append(' ');
                        prevSpace = true;
                    }
                } else {
                    sb.Append(ch);
                    prevSpace = false;
                }
            }
            if (sb.Length > 0 && sb[sb.Length - 1] == ' ') sb.Length--;
            return sb.ToString();
        }

        static string QueryProcessorName() {
            try {
                IntPtr HKEY_LOCAL_MACHINE = unchecked((IntPtr)(int)0x80000002);
                if (RegOpenKeyEx(HKEY_LOCAL_MACHINE, @"HARDWARE\DESCRIPTION\System\CentralProcessor\0", 0, 0x20019 /* KEY_READ */, out IntPtr hKey) == 0) {
                    try {
                        StringBuilder sb = new StringBuilder(256);
                        uint cbData = (uint)(sb.Capacity * 2);
                        if (RegQueryValueEx(hKey, "ProcessorNameString", IntPtr.Zero, out _, sb, ref cbData) == 0) {
                            string clean = CollapseWhitespace(sb.ToString());
                            clean = clean.Replace("(R)", "").Replace("(TM)", "");
                            clean = CollapseWhitespace(clean);
                            if (clean.StartsWith("Intel ")) clean = clean.Substring(6).Trim();
                            if (!string.IsNullOrEmpty(clean)) return clean;
                        }
                    } finally {
                        RegCloseKey(hKey);
                    }
                }
            } catch { }
            return "CPU";
        }

        // Cached telemetry (dynamic detection with zero hardcode)
        public static string CpuModel = QueryProcessorName();
        public static double CpuTemp = 0;
        public static string GpuModel = "NVIDIA GPU";
        public static double GpuTemp = 0;
        public static double GpuLoad = 0;
        public static double VramUsed = 0;
        public static double VramTotal = 0;
        public static double Fps = 0;

        public static void Retain() {
            lock (lockObj) {
                refCount++;
                if (workerThread == null || !workerThread.IsAlive) {
                    isRunning = true;
                    stopEvent.Reset();
                    lhmCts?.Dispose();
                    lhmCts = new CancellationTokenSource();
                    workerThread = new Thread(WorkerLoop) {
                        IsBackground = true,
                        Name = "NvBridgePlugin_Worker"
                    };
                    workerThread.Start();
                }
            }
        }

        public static void Release() {
            Thread? threadToJoin = null;
            lock (lockObj) {
                refCount--;
                if (refCount <= 0) {
                    refCount = 0;
                    isRunning = false;
                    stopEvent.Set();
                    try { lhmCts?.Cancel(); } catch { }
                    threadToJoin = workerThread;
                    workerThread = null;
                }
            }
            if (threadToJoin != null && threadToJoin.IsAlive && threadToJoin != Thread.CurrentThread) {
                try {
                    threadToJoin.Join(2500);
                } catch { }
            }
        }

        static void InitNvml() {
            try {
                if (NvmlInit() == 0) {
                    if (NvmlGetHandle(0, out nvmlDevice) == 0 && nvmlDevice != IntPtr.Zero) {
                        nvmlInitialized = true;
                        try {
                            byte[] buf = new byte[96];
                            if (NvmlGetName(nvmlDevice, buf, (uint)buf.Length) == 0) {
                                string name = Encoding.ASCII.GetString(buf).TrimEnd('\0').Trim();
                                if (name.StartsWith("NVIDIA ")) name = name.Substring(7).Trim();
                                if (!string.IsNullOrEmpty(name)) GpuModel = name;
                            }
                        } catch { }
                    }
                }
            } catch {
                nvmlInitialized = false;
            }
        }

        static CPUPkgTemp_v1[] tempBuffer = new CPUPkgTemp_v1[1];
        static GCHandle tempHandle;
        static IntPtr pTempBuf = IntPtr.Zero;

        static AvgFPS_v1[] fpsBuffer = new AvgFPS_v1[16];
        static GCHandle fpsHandle;
        static IntPtr pFpsBuf = IntPtr.Zero;

        static void InitFrameView() {
            try {
                string dllPath = @"C:\Program Files\NVIDIA Corporation\FrameViewSDK\bin\FvSDK_x64.dll";
                if (!File.Exists(dllPath)) return;

                IntPtr hModule = LoadLibrary(dllPath);
                if (hModule == IntPtr.Zero) return;
                fvModule = hModule;

                IntPtr pQi = GetProcAddress(hModule, "fv_QueryInterface");
                if (pQi == IntPtr.Zero) {
                    FreeLibrary(fvModule);
                    fvModule = IntPtr.Zero;
                    return;
                }

                var fvQi = Marshal.GetDelegateForFunctionPointer<FvQueryInterfaceDelegate>(pQi);
                var fvInit = Marshal.GetDelegateForFunctionPointer<FvInitDelegate>(fvQi(7));
                var fvCreateSession = Marshal.GetDelegateForFunctionPointer<FvCreateSessionDelegate>(fvQi(0));
                fvDestroySession = Marshal.GetDelegateForFunctionPointer<FvDestroySessionDelegate>(fvQi(1));
                var fvEnableMetrics = Marshal.GetDelegateForFunctionPointer<FvEnableMetricsDelegate>(fvQi(2));
                fvSampleData = Marshal.GetDelegateForFunctionPointer<FvSampleDataDelegate>(fvQi(3));
                fvReadData = Marshal.GetDelegateForFunctionPointer<FvReadDataDelegate>(fvQi(4));
                var fvStartSession = Marshal.GetDelegateForFunctionPointer<FvStartSessionDelegate>(fvQi(5));
                fvStopSession = Marshal.GetDelegateForFunctionPointer<FvStopSessionDelegate>(fvQi(6));
                IntPtr pShutdown = fvQi(8);
                fvShutdown = pShutdown != IntPtr.Zero ? Marshal.GetDelegateForFunctionPointer<FvShutdownDelegate>(pShutdown) : null;

                fvInit(hModule, pQi);
                int rCreate = fvCreateSession(out fvSession);
                if (rCreate == 0 && fvSession != IntPtr.Zero) {
                    fvEnableMetrics(fvSession, new uint[] { eAvgFPS, eCPUPkgTemp }, 2);
                    int rStart = fvStartSession(fvSession);
                    if (rStart == 0 || rStart == 0x14 /* FV_SDK_SESSION_IN_PROGRESS */) {
                        tempBuffer[0].baseMetric.baseversion = (uint)(Marshal.SizeOf<BaseMetric_v1>() | (1 << 16));
                        tempBuffer[0].version = (uint)(Marshal.SizeOf<CPUPkgTemp_v1>() | (1 << 16));
                        tempHandle = GCHandle.Alloc(tempBuffer, GCHandleType.Pinned);
                        pTempBuf = tempHandle.AddrOfPinnedObject();

                        for (int i = 0; i < fpsBuffer.Length; i++) {
                            fpsBuffer[i].baseMetric.baseversion = (uint)(Marshal.SizeOf<BaseMetric_v1>() | (1 << 16));
                            fpsBuffer[i].version = (uint)(Marshal.SizeOf<AvgFPS_v1>() | (1 << 16));
                            fpsBuffer[i].mFPS.version = (uint)(Marshal.SizeOf<FPS_v1>() | (1 << 16));
                        }
                        fpsHandle = GCHandle.Alloc(fpsBuffer, GCHandleType.Pinned);
                        pFpsBuf = fpsHandle.AddrOfPinnedObject();

                        fvInitialized = true;
                        return;
                    }
                    try { fvDestroySession?.Invoke(fvSession); } catch { }
                    fvSession = IntPtr.Zero;
                }

                try { fvShutdown?.Invoke(); } catch { }
                fvSampleData = null;
                fvReadData = null;
                fvStopSession = null;
                fvDestroySession = null;
                fvShutdown = null;
                if (fvModule != IntPtr.Zero) {
                    FreeLibrary(fvModule);
                    fvModule = IntPtr.Zero;
                }
            } catch {
                fvInitialized = false;
                if (fvModule != IntPtr.Zero) {
                    try { FreeLibrary(fvModule); } catch { }
                    fvModule = IntPtr.Zero;
                }
            }
        }

        static string GetProcessBaseName(int pid) {
            try {
                using Process p = Process.GetProcessById(pid);
                return p.ProcessName.ToLowerInvariant();
            } catch {
                return "";
            }
        }

        static readonly HashSet<string> NonGameProcesses = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
            "dwm", "explorer", "rainmeter", "applicationframehost",
            "taskmgr", "cmd", "powershell", "pwsh",
            "conhost", "windowsterminal", "system", "idle",
            "chrome", "msedge", "firefox", "opera",
            "brave", "vivaldi", "tor",
            "code", "antigravity", "devenv", "rider64",
            "idea64", "clion64", "pycharm64",
            "notepad", "notepad++", "discord", "telegram",
            "spotify", "steam", "steamwebhelper",
            "epicgameslauncher", "galaxyclient", "battlenet",
            "origin", "ea", "nvcontainer", "nvidia share",
            "geforce_now", "librehardwaremonitor", "nvbridge", "lhmbridge"
        };

        static bool IsNonGameProcess(string name) {
            if (string.IsNullOrEmpty(name)) return true;
            if (NonGameProcesses.Contains(name)) return true;
            if (name.StartsWith("chrome", StringComparison.OrdinalIgnoreCase) ||
                name.StartsWith("msedge", StringComparison.OrdinalIgnoreCase) ||
                name.StartsWith("antigravity", StringComparison.OrdinalIgnoreCase)) {
                return true;
            }
            return false;
        }

        static void CleanupNative() {
            lock (nativeLifecycleLock) {
                if (fvInitialized || fvSession != IntPtr.Zero) {
                    if (fvSession != IntPtr.Zero) {
                        try { fvStopSession?.Invoke(fvSession); } catch { }
                        try { fvDestroySession?.Invoke(fvSession); } catch { }
                        fvSession = IntPtr.Zero;
                    }
                    try { fvShutdown?.Invoke(); } catch { }
                    fvInitialized = false;
                }
                fvSampleData = null;
                fvReadData = null;
                fvStopSession = null;
                fvDestroySession = null;
                fvShutdown = null;
                if (fvModule != IntPtr.Zero) {
                    try { FreeLibrary(fvModule); } catch { }
                    fvModule = IntPtr.Zero;
                }
                if (tempHandle.IsAllocated) {
                    try { tempHandle.Free(); } catch { }
                    pTempBuf = IntPtr.Zero;
                }
                if (fpsHandle.IsAllocated) {
                    try { fpsHandle.Free(); } catch { }
                    pFpsBuf = IntPtr.Zero;
                }
                if (nvmlInitialized) {
                    try { NvmlShutdown(); } catch { }
                    nvmlInitialized = false;
                    nvmlDevice = IntPtr.Zero;
                }
                nextNvmlRetryTicks = 0;
                nextFvRetryTicks = 0;
                nextLhmProbeTicks = 0;
                lastFgPid = 0;
                lastFgIsNonGame = true;
            }
        }

        static void WorkerLoop() {
            try {
                lock (nativeLifecycleLock) {
                    if (isRunning) {
                        try {
                            InitNvml();
                            if (!nvmlInitialized) nextNvmlRetryTicks = Environment.TickCount64 + 60_000;
                        } catch { nextNvmlRetryTicks = Environment.TickCount64 + 60_000; }
                        try {
                            InitFrameView();
                            if (!fvInitialized) nextFvRetryTicks = Environment.TickCount64 + 60_000;
                        } catch { nextFvRetryTicks = Environment.TickCount64 + 60_000; }
                    }
                }

                while (isRunning) {
                    if (refCount <= 0) {
                        stopEvent.Wait(500);
                        continue;
                    }

                    try {
                        long nowTicks = Environment.TickCount64;

                        // 1. NVML
                        if (!isRunning) break;
                        if (!nvmlInitialized && nowTicks >= nextNvmlRetryTicks) {
                            lock (nativeLifecycleLock) {
                                if (isRunning && !nvmlInitialized) {
                                    InitNvml();
                                    if (!nvmlInitialized) nextNvmlRetryTicks = nowTicks + 60_000;
                                }
                            }
                        }
                        if (isRunning && nvmlInitialized && nvmlDevice != IntPtr.Zero) {
                            uint gTemp;
                            if (NvmlGetTemp(nvmlDevice, 0, out gTemp) == 0) {
                                GpuTemp = gTemp;
                            }

                            NvmlUtilization util;
                            if (NvmlGetUtilization(nvmlDevice, out util) == 0) {
                                GpuLoad = util.gpu;
                            }

                            NvmlMemory mem;
                            if (NvmlGetMemory(nvmlDevice, out mem) == 0) {
                                VramUsed = mem.used / (1024.0 * 1024.0 * 1024.0);
                                VramTotal = mem.total / (1024.0 * 1024.0 * 1024.0);
                            }
                        }

                        // 2. FrameView SDK
                        if (!isRunning) break;
                        if (!fvInitialized && nowTicks >= nextFvRetryTicks) {
                            lock (nativeLifecycleLock) {
                                if (isRunning && !fvInitialized) {
                                    InitFrameView();
                                    if (!fvInitialized) nextFvRetryTicks = nowTicks + 60_000;
                                }
                            }
                        }
                        if (isRunning && fvInitialized && fvSession != IntPtr.Zero && fvSampleData != null && fvReadData != null && pTempBuf != IntPtr.Zero) {
                            try {
                                fvSampleData(fvSession, 0);

                                // CPU Package Temp
                                Samples sTemp = new Samples {
                                    version = (uint)(Marshal.SizeOf<Samples>() | (1 << 16)),
                                    type = eCPUPkgTemp,
                                    mNumSamples = (IntPtr)1,
                                    mData = pTempBuf
                                };

                                if (fvReadData(fvSession, ref sTemp, 1) == 0) {
                                    if (tempBuffer[0].mCPUPkgTemp > 0) {
                                        CpuTemp = Math.Round(tempBuffer[0].mCPUPkgTemp);
                                    }
                                }
                            } catch { }

                            // FPS активной игры
                            try {
                                if (!isRunning) break;
                                uint fgPid = 0;
                                IntPtr fgWnd = GetForegroundWindow();
                                if (fgWnd != IntPtr.Zero) {
                                    GetWindowThreadProcessId(fgWnd, out fgPid);
                                }

                                double detectedFps = 0;
                                if (fgPid > 0 && pFpsBuf != IntPtr.Zero) {
                                    if (fgPid != lastFgPid) {
                                        lastFgPid = fgPid;
                                        lastFgIsNonGame = IsNonGameProcess(GetProcessBaseName((int)fgPid));
                                    }
                                    if (!lastFgIsNonGame) {
                                        Samples sFps = new Samples {
                                            version = (uint)(Marshal.SizeOf<Samples>() | (1 << 16)),
                                            type = eAvgFPS,
                                            mNumSamples = (IntPtr)fpsBuffer.Length,
                                            mData = pFpsBuf
                                        };

                                        if (fvReadData(fvSession, ref sFps, 1) == 0) {
                                            long count = sFps.mNumSamples.ToInt64();
                                            if (count > fpsBuffer.Length) count = fpsBuffer.Length;
                                            for (int i = 0; i < count; i++) {
                                                if ((int)fpsBuffer[i].mFPS.PID == (int)fgPid && fpsBuffer[i].mFPS.AvgFPS > 0) {
                                                    detectedFps = Math.Round(fpsBuffer[i].mFPS.AvgFPS);
                                                    break;
                                                }
                                            }
                                        }
                                    }
                                }
                                Fps = detectedFps;
                            } catch { }
                        }

                        // 3. Fallback to LibreHardwareMonitor web server if CPU temp not available
                        if (!isRunning) break;
                        if (CpuTemp <= 0 && nowTicks >= nextLhmProbeTicks) {
                            bool lhmOk = false;
                            try {
                                var token = lhmCts?.Token ?? CancellationToken.None;
                                using var req = new HttpRequestMessage(HttpMethod.Get, "http://127.0.0.1:8085/data.json");
                                using var resp = lhmClient.Send(req, token);
                                if (resp.IsSuccessStatusCode) {
                                    lhmOk = true;
                                    using var stream = resp.Content.ReadAsStream(token);
                                    using var reader = new StreamReader(stream, Encoding.UTF8);
                                    string json = reader.ReadToEnd();
                                    int idx = json.IndexOf("\"CPU Package\"");
                                    if (idx < 0) idx = json.IndexOf("\"Core Average\"");
                                    if (idx < 0) idx = json.IndexOf("\"CPU Total\"");
                                    if (idx >= 0) {
                                        int valIdx = json.IndexOf("\"Value\":", idx);
                                        if (valIdx >= 0 && valIdx - idx < 200) {
                                            int start = json.IndexOf('"', valIdx + 8) + 1;
                                            int end = json.IndexOf('°', start);
                                            if (start > 0 && end > start) {
                                                string str = json.Substring(start, end - start).Trim().Replace(',', '.');
                                                if (double.TryParse(str, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out double t) && t > 0) {
                                                    CpuTemp = Math.Round(t);
                                                }
                                            }
                                        }
                                    }
                                }
                            } catch { }
                            if (!lhmOk) {
                                nextLhmProbeTicks = nowTicks + 60_000;
                            }
                        }
                    } catch { }

                    if (!isRunning) break;
                    stopEvent.Wait(2000);
                }
            } finally {
                CleanupNative();
            }
        }
    }

    // --- Rainmeter Measure Instance ---
    public class MeasureInstance {
        public string Metric = "";
        IntPtr stringBuffer = IntPtr.Zero;
        string? lastStringVal;

        [DllImport("Rainmeter.dll", EntryPoint = "RmReadString", CharSet = CharSet.Unicode)]
        static extern IntPtr RmReadString(IntPtr rm, string option, string defValue, bool replaceVariables = true);

        public unsafe void Reload(IntPtr rm, double* maxValue) {
            try {
                IntPtr p = RmReadString(rm, "Metric", "");
                if (p != IntPtr.Zero) {
                    Metric = Marshal.PtrToStringUni(p) ?? "";
                }
            } catch { }
        }

        public double Update() {
            string m = Metric.ToLowerInvariant();
            if (m == "cputemp") return HardwareEngine.CpuTemp;
            if (m == "gputemp") return HardwareEngine.GpuTemp;
            if (m == "gpuload") return HardwareEngine.GpuLoad;
            if (m == "vramused") return HardwareEngine.VramUsed;
            if (m == "vramtotal") return HardwareEngine.VramTotal;
            if (m == "fps") return HardwareEngine.Fps;
            return 0.0;
        }

        public IntPtr GetString() {
            string val = "";
            string m = Metric.ToLowerInvariant();
            if (m == "cpumodel") {
                val = HardwareEngine.CpuModel;
            } else if (m == "cputemp") {
                val = HardwareEngine.CpuTemp > 0 ? HardwareEngine.CpuTemp.ToString("0") : "--";
            } else if (m == "gpumodel") {
                val = HardwareEngine.GpuModel;
            } else if (m == "gputemp") {
                val = HardwareEngine.GpuTemp > 0 ? HardwareEngine.GpuTemp.ToString("0") : "--";
            } else if (m == "gpuload") {
                val = HardwareEngine.GpuLoad.ToString("0");
            } else if (m == "gpusummary") {
                string temp = HardwareEngine.GpuTemp > 0 ? HardwareEngine.GpuTemp.ToString("0") + "°C" : "--°C";
                val = $"{HardwareEngine.GpuLoad:0}% | {temp}";
            } else if (m == "vramsummary") {
                string used = HardwareEngine.VramUsed > 0 ? HardwareEngine.VramUsed.ToString("0.0", System.Globalization.CultureInfo.InvariantCulture) : "--";
                string tot = HardwareEngine.VramTotal > 0 ? HardwareEngine.VramTotal.ToString("0.0", System.Globalization.CultureInfo.InvariantCulture) : "--";
                val = $"VRAM: {used} / {tot} GiB";
            } else if (m == "fps") {
                val = HardwareEngine.Fps > 0 ? $"FPS: {HardwareEngine.Fps:0}" : "FPS: —";
            }

            if (stringBuffer != IntPtr.Zero && val == lastStringVal) {
                return stringBuffer;
            }
            if (stringBuffer != IntPtr.Zero) {
                Marshal.FreeHGlobal(stringBuffer);
                stringBuffer = IntPtr.Zero;
            }
            lastStringVal = val;
            stringBuffer = Marshal.StringToHGlobalUni(val);
            return stringBuffer;
        }

        public void Dispose() {
            lastStringVal = null;
            if (stringBuffer != IntPtr.Zero) {
                Marshal.FreeHGlobal(stringBuffer);
                stringBuffer = IntPtr.Zero;
            }
        }
    }

    // --- Rainmeter Native C API Exports ---
    public static unsafe class PluginExports {
        [UnmanagedCallersOnly(EntryPoint = "Initialize")]
        public static void Initialize(IntPtr* data, IntPtr rm) {
            HardwareEngine.Retain();
            var instance = new MeasureInstance();
            instance.Reload(rm, null);
            GCHandle handle = GCHandle.Alloc(instance);
            *data = (IntPtr)handle;
        }

        [UnmanagedCallersOnly(EntryPoint = "Reload")]
        public static void Reload(IntPtr data, IntPtr rm, double* maxValue) {
            if (data != IntPtr.Zero) {
                GCHandle handle = (GCHandle)data;
                if (handle.Target is MeasureInstance instance) {
                    instance.Reload(rm, maxValue);
                }
            }
        }

        [UnmanagedCallersOnly(EntryPoint = "Update")]
        public static double Update(IntPtr data) {
            if (data != IntPtr.Zero) {
                GCHandle handle = (GCHandle)data;
                if (handle.Target is MeasureInstance instance) {
                    return instance.Update();
                }
            }
            return 0.0;
        }

        [UnmanagedCallersOnly(EntryPoint = "GetString")]
        public static IntPtr GetString(IntPtr data) {
            if (data != IntPtr.Zero) {
                GCHandle handle = (GCHandle)data;
                if (handle.Target is MeasureInstance instance) {
                    return instance.GetString();
                }
            }
            return IntPtr.Zero;
        }

        [UnmanagedCallersOnly(EntryPoint = "ExecuteBang")]
        public static void ExecuteBang(IntPtr data, IntPtr args) { }

        [UnmanagedCallersOnly(EntryPoint = "Finalize")]
        public static void Finalize(IntPtr data) {
            if (data != IntPtr.Zero) {
                GCHandle handle = (GCHandle)data;
                if (handle.Target is MeasureInstance instance) {
                    instance.Dispose();
                }
                if (handle.IsAllocated) {
                    handle.Free();
                }
            }
            HardwareEngine.Release();
        }
    }
}
