# Antigravity Usage PiP Floating Widget
# - Native Per-Monitor DPI v2 sharpness
# - Event-driven Win32 SetWinEventHook (0ms lag, 0% idle CPU)
# - Auto-attaches whenever Antigravity starts
# - Official data source: agy usage --json

$ErrorActionPreference = "Stop"

# --- Win32 DPI & Event-Driven Native Docking Engine ---
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public class WinEventDockController : IDisposable {
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    public delegate void WinEventDelegate(
        IntPtr hWinEventHook, uint eventType, IntPtr hwnd,
        int idObject, int idChild, uint dwEventThread, uint dwmsEventTime);

    private const uint WINEVENT_OUTOFCONTEXT = 0x0000;
    private const uint WINEVENT_SKIPOWNPROCESS = 0x0002;
    private const uint EVENT_SYSTEM_FOREGROUND = 0x0003;
    private const uint EVENT_SYSTEM_MINIMIZESTART = 0x0016;
    private const uint EVENT_SYSTEM_MINIMIZEEND = 0x0017;
    private const uint EVENT_OBJECT_LOCATIONCHANGE = 0x800B;
    private const int OBJID_WINDOW = 0;

    private static readonly IntPtr HWND_TOPMOST = new IntPtr(-1);
    private const uint SWP_NOSIZE = 0x0001;
    private const uint SWP_NOACTIVATE = 0x0010;
    private const uint SWP_NOOWNERZORDER = 0x0200;
    private const int SW_HIDE = 0;
    private const int SW_SHOWNOACTIVATE = 4;

    [DllImport("user32.dll")]
    public static extern bool SetProcessDpiAwarenessContext(IntPtr dpiContext);

    [DllImport("shcore.dll")]
    public static extern int SetProcessDpiAwareness(int value);

    [DllImport("user32.dll")]
    public static extern uint GetDpiForWindow(IntPtr hwnd);

    [DllImport("dwmapi.dll")]
    public static extern int DwmGetWindowAttribute(IntPtr hwnd, int dwAttribute, out RECT pvAttribute, int cbAttribute);

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hwnd, out RECT lpRect);

    [DllImport("user32.dll")]
    public static extern bool IsWindow(IntPtr hwnd);

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hwnd);

    [DllImport("user32.dll")]
    public static extern bool IsIconic(IntPtr hwnd);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint processId);

    [DllImport("user32.dll")]
    private static extern IntPtr SetWinEventHook(
        uint eventMin, uint eventMax, IntPtr hmodWinEventProc,
        WinEventDelegate lpfnWinEventProc, uint idProcess, uint idThread, uint dwFlags);

    [DllImport("user32.dll")]
    private static extern bool UnhookWinEvent(IntPtr hWinEventHook);

    [DllImport("user32.dll")]
    private static extern bool SetWindowPos(
        IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

    [DllImport("user32.dll")]
    private static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    public static void EnablePerMonitorDpiV2() {
        try {
            if (!SetProcessDpiAwarenessContext(new IntPtr(-4))) {
                SetProcessDpiAwareness(2);
            }
        } catch {
            try { SetProcessDpiAwareness(2); } catch {}
        }
    }

    public static bool TryGetVisibleRect(IntPtr hwnd, out RECT rect) {
        rect = new RECT();
        if (hwnd == IntPtr.Zero) return false;
        if (DwmGetWindowAttribute(hwnd, 9, out rect, Marshal.SizeOf(typeof(RECT))) == 0) {
            return true;
        }
        return GetWindowRect(hwnd, out rect);
    }

    public static double GetScaleFactor(IntPtr hwnd) {
        try {
            uint dpi = GetDpiForWindow(hwnd);
            if (dpi >= 96) return dpi / 96.0;
        } catch {}
        return 1.0;
    }

    public IntPtr SelfHwnd { get; set; }
    public IntPtr TargetHwnd { get; private set; }
    public uint TargetPid { get; private set; }
    public double OffsetXDip { get; set; }
    public double OffsetBottomDip { get; set; }
    public bool ManuallyHidden { get; set; }
    public bool IsDragging { get; set; }
    public bool IsShown { get { return _isShown && SelfHwnd != IntPtr.Zero && IsWindowVisible(SelfHwnd); } }

    private IntPtr _locHook = IntPtr.Zero;
    private IntPtr _fgHook = IntPtr.Zero;
    private IntPtr _minHook = IntPtr.Zero;
    private WinEventDelegate _locProc;
    private WinEventDelegate _stateProc;
    private int _lastX = int.MinValue;
    private int _lastY = int.MinValue;
    private bool _isShown = true;

    public WinEventDockController() {
        _locProc = new WinEventDelegate(OnLocationChanged);
        _stateProc = new WinEventDelegate(OnWindowStateChanged);

        // Global lightweight hooks for foreground / minimize transitions
        _fgHook = SetWinEventHook(
            EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND,
            IntPtr.Zero, _stateProc, 0, 0, WINEVENT_OUTOFCONTEXT);

        _minHook = SetWinEventHook(
            EVENT_SYSTEM_MINIMIZESTART, EVENT_SYSTEM_MINIMIZEEND,
            IntPtr.Zero, _stateProc, 0, 0, WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
    }

    public void AttachTarget(IntPtr targetHwnd) {
        if (targetHwnd == TargetHwnd && targetHwnd != IntPtr.Zero && IsWindow(targetHwnd)) {
            return;
        }

        if (_locHook != IntPtr.Zero) {
            UnhookWinEvent(_locHook);
            _locHook = IntPtr.Zero;
        }

        TargetHwnd = targetHwnd;
        TargetPid = 0;

        if (targetHwnd != IntPtr.Zero && IsWindow(targetHwnd)) {
            uint pid;
            GetWindowThreadProcessId(targetHwnd, out pid);
            TargetPid = pid;
            // Scoped ONLY to Antigravity's process ID -> 0 events from any other app!
            _locHook = SetWinEventHook(
                EVENT_OBJECT_LOCATIONCHANGE, EVENT_OBJECT_LOCATIONCHANGE,
                IntPtr.Zero, _locProc, pid, 0, WINEVENT_OUTOFCONTEXT);
        }

        SyncNow(true);
    }

    private void OnLocationChanged(
        IntPtr hWinEventHook, uint eventType, IntPtr hwnd,
        int idObject, int idChild, uint dwEventThread, uint dwmsEventTime) {
        if (idObject != OBJID_WINDOW || idChild != 0) return;
        if (hwnd != TargetHwnd) return;
        SyncPositionOnly();
    }

    private void OnWindowStateChanged(
        IntPtr hWinEventHook, uint eventType, IntPtr hwnd,
        int idObject, int idChild, uint dwEventThread, uint dwmsEventTime) {
        SyncNow(false);
    }

    private void SetVisible(bool show) {
        if (SelfHwnd == IntPtr.Zero) return;
        if (show) {
            if (!_isShown || !IsWindowVisible(SelfHwnd)) {
                ShowWindow(SelfHwnd, SW_SHOWNOACTIVATE);
                _isShown = true;
            }
        } else {
            if (_isShown || IsWindowVisible(SelfHwnd)) {
                ShowWindow(SelfHwnd, SW_HIDE);
                _isShown = false;
            }
        }
    }

    private void SyncPositionOnly() {
        if (IsDragging || ManuallyHidden || SelfHwnd == IntPtr.Zero || TargetHwnd == IntPtr.Zero) return;

        RECT agyRect;
        if (!TryGetVisibleRect(TargetHwnd, out agyRect)) return;

        RECT selfRect;
        int selfHeightPx = 126;
        if (GetWindowRect(SelfHwnd, out selfRect) && (selfRect.Bottom - selfRect.Top) > 20) {
            selfHeightPx = selfRect.Bottom - selfRect.Top;
        }

        double scale = GetScaleFactor(TargetHwnd);
        int targetX = agyRect.Left + (int)Math.Round(OffsetXDip * scale);
        int targetY = agyRect.Bottom - (int)Math.Round(OffsetBottomDip * scale) - selfHeightPx;

        if (targetX != _lastX || targetY != _lastY) {
            _lastX = targetX;
            _lastY = targetY;
            SetWindowPos(SelfHwnd, HWND_TOPMOST, targetX, targetY, 0, 0,
                SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOOWNERZORDER);
        }
    }

    public void SyncNow(bool forcePos) {
        if (IsDragging || SelfHwnd == IntPtr.Zero) return;

        if (ManuallyHidden) {
            SetVisible(false);
            return;
        }

        if (TargetHwnd == IntPtr.Zero || !IsWindow(TargetHwnd)) {
            SetVisible(false);
            return;
        }

        if (IsIconic(TargetHwnd) || !IsWindowVisible(TargetHwnd)) {
            SetVisible(false);
            return;
        }

        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero) return; // Ignore transient null foreground during focus transitions

        uint fgPid = 0;
        GetWindowThreadProcessId(fg, out fgPid);
        bool isAgyActive = (fg == TargetHwnd) || (fg == SelfHwnd) || (TargetPid != 0 && fgPid == TargetPid);
        if (!isAgyActive) {
            SetVisible(false);
            return;
        }

        if (forcePos) {
            _lastX = int.MinValue;
            _lastY = int.MinValue;
        }
        SyncPositionOnly();
        SetVisible(true);
    }

    public bool CaptureCurrentOffset(out double offsetX, out double offsetBottom) {
        offsetX = OffsetXDip;
        offsetBottom = OffsetBottomDip;
        if (SelfHwnd == IntPtr.Zero || TargetHwnd == IntPtr.Zero || !IsWindow(TargetHwnd)) return false;

        RECT agyRect, selfRect;
        if (!TryGetVisibleRect(TargetHwnd, out agyRect)) return false;
        if (!GetWindowRect(SelfHwnd, out selfRect)) return false;

        double scale = GetScaleFactor(TargetHwnd);
        offsetX = Math.Round((selfRect.Left - agyRect.Left) / scale);
        offsetBottom = Math.Round((agyRect.Bottom - selfRect.Bottom) / scale);
        OffsetXDip = offsetX;
        OffsetBottomDip = offsetBottom;
        _lastX = selfRect.Left;
        _lastY = selfRect.Top;
        return true;
    }

    public void Dispose() {
        if (_locHook != IntPtr.Zero) { UnhookWinEvent(_locHook); _locHook = IntPtr.Zero; }
        if (_fgHook != IntPtr.Zero)  { UnhookWinEvent(_fgHook);  _fgHook = IntPtr.Zero; }
        if (_minHook != IntPtr.Zero) { UnhookWinEvent(_minHook); _minHook = IntPtr.Zero; }
    }
}
"@

[WinEventDockController]::EnablePerMonitorDpiV2()

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# Single-instance guard
$createdNew = $false
$script:Mutex = New-Object System.Threading.Mutex($true, "Global\AntigravityUsagePipWidget_SingleInstance", [ref]$createdNew)
if (-not $createdNew) {
    exit 0
}

$script:AppDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:StatePath = Join-Path $script:AppDir "state.json"
$script:AgyPath = Join-Path $env:LOCALAPPDATA "agy\bin\agy.exe"
if (-not (Test-Path $script:AgyPath)) {
    $cmd = Get-Command agy -ErrorAction SilentlyContinue
    if ($cmd) { $script:AgyPath = $cmd.Source }
}

$script:DefaultOffsetX = 13.0
$script:DefaultOffsetBottom = 42.0

$script:State = [ordered]@{
    OffsetX       = $script:DefaultOffsetX
    OffsetBottom  = $script:DefaultOffsetBottom
    SelectedGroup = 0
    Lang          = "ko"
}

function Load-WidgetState {
    if (Test-Path $script:StatePath) {
        try {
            $saved = Get-Content -Path $script:StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($null -ne $saved.OffsetX) { $script:State.OffsetX = [double]$saved.OffsetX }
            if ($null -ne $saved.OffsetBottom) { $script:State.OffsetBottom = [double]$saved.OffsetBottom }
            if ($null -ne $saved.SelectedGroup) { $script:State.SelectedGroup = [int]$saved.SelectedGroup }
            if ($saved.Lang -in @("ko", "en")) { $script:State.Lang = [string]$saved.Lang }
        } catch {}
    }
}

$script:I18n = @{
    ko = @{
        TitleFmt       = "사용량 ({0})"
        WeeklyLabel    = "주간 한도"
        FiveHourLabel  = "5시간 한도"
        RemainingFmt   = "{0}% 남음"
        Loading        = "불러오는 중..."
        NoCli          = "agy CLI 없음"
        FetchFailed    = "조회 실패 (다시 시도)"
        ParseError     = "파싱 오류"
        FullQuota      = "한도 100% 유지 중"
        ResetSoon      = "곧 충전"
        ResetDaysHours = "{0}일 {1}시간 후 충전"
        ResetHoursMins = "{0}시간 {1}분 후 충전"
        ResetMins      = "{0}분 후 충전"
        TipWeekly      = "주간 충전"
        TipFiveHour    = "5시간 충전"
        TipUpdated     = "최근 갱신"
        SwitchTip      = "모델 전환 (Gemini / Claude·GPT)"
        RefreshTip     = "지금 새로고침"
        CloseTip       = "위젯 닫기"
        TrayText       = "Antigravity 사용량 위젯"
        TrayToggle     = "위젯 보이기 / 숨기기"
        TrayResetPos   = "기본 위치로 되돌리기 (Settings 위)"
        TrayLang       = "언어 전환 (한국어 → English)"
        TrayRefresh    = "지금 새로고침"
        TrayExit       = "종료"
    }
    en = @{
        TitleFmt       = "Usage ({0})"
        WeeklyLabel    = "Weekly Limit"
        FiveHourLabel  = "5-Hour Limit"
        RemainingFmt   = "{0}% left"
        Loading        = "Loading..."
        NoCli          = "agy CLI not found"
        FetchFailed    = "Fetch failed (retry)"
        ParseError     = "Parse error"
        FullQuota      = "100% full"
        ResetSoon      = "Resets soon"
        ResetDaysHours = "Resets in {0}d {1}h"
        ResetHoursMins = "Resets in {0}h {1}m"
        ResetMins      = "Resets in {0}m"
        TipWeekly      = "Weekly reset"
        TipFiveHour    = "5h reset"
        TipUpdated     = "Updated"
        SwitchTip      = "Switch model group (Gemini / Claude·GPT)"
        RefreshTip     = "Refresh now"
        CloseTip       = "Close widget"
        TrayText       = "Antigravity Usage Widget"
        TrayToggle     = "Show / Hide Widget"
        TrayResetPos   = "Reset Position (Above Settings)"
        TrayLang       = "Switch Language (English → 한국어)"
        TrayRefresh    = "Refresh Now"
        TrayExit       = "Exit"
    }
}

function T([string]$key) {
    $lang = if ($script:State.Lang -eq "en") { "en" } else { "ko" }
    return $script:I18n[$lang][$key]
}

function Save-WidgetState {
    try {
        $script:State | ConvertTo-Json | Set-Content -Path $script:StatePath -Encoding UTF8
    } catch {}
}

Load-WidgetState

# --- Helpers ---
function Format-GroupShortName([string]$name) {
    if ($name -match "Gemini") { return "Gemini" }
    if ($name -match "Claude|GPT") { return "Claude / GPT" }
    return $name
}

function Format-RemainingTime([string]$isoTime) {
    if ([string]::IsNullOrWhiteSpace($isoTime)) { return $null }
    try {
        $resetUtc = [DateTimeOffset]::Parse($isoTime).UtcDateTime
        $diff = $resetUtc - [DateTime]::UtcNow
        if ($diff.TotalSeconds -le 0) { return (T "ResetSoon") }
        $days = [int][Math]::Floor($diff.TotalDays)
        $hours = $diff.Hours
        $mins = $diff.Minutes
        if ($days -gt 0) {
            return ((T "ResetDaysHours") -f $days, $hours)
        } elseif ($hours -gt 0) {
            return ((T "ResetHoursMins") -f $hours, $mins)
        } else {
            return ((T "ResetMins") -f $mins)
        }
    } catch {
        return $null
    }
}

$script:BrushConverter = New-Object System.Windows.Media.BrushConverter
function To-Brush([string]$hex) { return $script:BrushConverter.ConvertFromString($hex) }

function Get-BarBrush([int]$pct) {
    if ($pct -le 5) { return To-Brush "#EF4444" }
    if ($pct -le 20) { return To-Brush "#F59E0B" }
    return To-Brush "#3B82F6"
}

function Get-PercentBrush([int]$pct) {
    if ($pct -le 5) { return To-Brush "#F87171" }
    if ($pct -le 20) { return To-Brush "#FBBF24" }
    return To-Brush "#60A5FA"
}

function Find-AntigravityWindow {
    $procs = Get-Process -Name "Antigravity" -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }
    if ($procs) {
        return ($procs | Select-Object -First 1).MainWindowHandle
    }
    return [IntPtr]::Zero
}

# --- Crisp Vector XAML UI ---
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Antigravity 사용량 위젯"
        Width="234"
        SizeToContent="Height"
        WindowStyle="None"
        AllowsTransparency="True"
        Background="Transparent"
        ResizeMode="NoResize"
        ShowInTaskbar="False"
        Topmost="True"
        UseLayoutRounding="True"
        SnapsToDevicePixels="True"
        TextOptions.TextFormattingMode="Display"
        TextOptions.TextRenderingMode="ClearType"
        RenderOptions.ClearTypeHint="Enabled">
    <Window.Resources>
        <Style x:Key="IconBtn" TargetType="Button">
            <Setter Property="Width" Value="21"/>
            <Setter Property="Height" Value="21"/>
            <Setter Property="Margin" Value="3,0,0,0"/>
            <Setter Property="Background" Value="#202025"/>
            <Setter Property="Foreground" Value="#A1A1AA"/>
            <Setter Property="BorderBrush" Value="#2F2F37"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="UseLayoutRounding" Value="True"/>
            <Setter Property="SnapsToDevicePixels" Value="True"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd"
                                Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="5">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#2D2D36"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Border x:Name="CardBorder"
            Padding="11,9,11,9"
            CornerRadius="9"
            Background="#16161A"
            BorderBrush="#2E2E36"
            BorderThickness="1">
        <StackPanel>
            <!-- Header -->
            <Grid Margin="0,0,0,8">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>

                <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                    <Ellipse x:Name="StatusDot" Width="7" Height="7" Fill="#22C55E" Margin="0,1,6,0"/>
                    <TextBlock x:Name="TitleText"
                               Text="사용량 (Gemini)"
                               Foreground="#F4F4F5"
                               FontFamily="Malgun Gothic, Segoe UI"
                               FontSize="12"
                               FontWeight="Bold"
                               VerticalAlignment="Center"/>
                </StackPanel>

                <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button x:Name="SwitchBtn" Style="{StaticResource IconBtn}" Content="⇄" ToolTip="모델 전환 (Gemini / Claude·GPT)"/>
                    <Button x:Name="RefreshBtn" Style="{StaticResource IconBtn}" Content="↻" ToolTip="지금 새로고침"/>
                    <Button x:Name="CloseBtn" Style="{StaticResource IconBtn}" Content="×" FontSize="13" ToolTip="위젯 닫기"/>
                </StackPanel>
            </Grid>

            <!-- Weekly Limit -->
            <Grid Margin="0,0,0,4">
                <TextBlock x:Name="WeeklyLabelText"
                           Text="주간 한도"
                           Foreground="#B4B4BC"
                           FontFamily="Malgun Gothic, Segoe UI"
                           FontSize="11"/>
                <TextBlock x:Name="WeeklyPctText"
                           Text="--%"
                           HorizontalAlignment="Right"
                           Foreground="#60A5FA"
                           FontFamily="Malgun Gothic, Segoe UI"
                           FontSize="11"
                           FontWeight="Bold"/>
            </Grid>
            <Border x:Name="WeeklyTrack" Height="5" CornerRadius="2.5" Background="#27272E" Margin="0,0,0,8" ClipToBounds="True">
                <Border x:Name="WeeklyFill" Height="5" CornerRadius="2.5" Background="#3B82F6" HorizontalAlignment="Left" Width="0"/>
            </Border>

            <!-- 5-Hour Limit -->
            <Grid Margin="0,0,0,4">
                <TextBlock x:Name="FiveHourLabelText"
                           Text="5시간 한도"
                           Foreground="#B4B4BC"
                           FontFamily="Malgun Gothic, Segoe UI"
                           FontSize="11"/>
                <TextBlock x:Name="FiveHourPctText"
                           Text="--%"
                           HorizontalAlignment="Right"
                           Foreground="#60A5FA"
                           FontFamily="Malgun Gothic, Segoe UI"
                           FontSize="11"
                           FontWeight="Bold"/>
            </Grid>
            <Border x:Name="FiveHourTrack" Height="5" CornerRadius="2.5" Background="#27272E" Margin="0,0,0,8" ClipToBounds="True">
                <Border x:Name="FiveHourFill" Height="5" CornerRadius="2.5" Background="#3B82F6" HorizontalAlignment="Left" Width="0"/>
            </Border>

            <!-- Footer -->
            <Grid>
                <TextBlock x:Name="ResetText"
                           Text="불러오는 중..."
                           Foreground="#8A8A96"
                           FontFamily="Malgun Gothic, Segoe UI"
                           FontSize="10.5"/>
                <TextBlock x:Name="BadgeText"
                           Text="Antigravity"
                           HorizontalAlignment="Right"
                           Foreground="#8A8A96"
                           FontFamily="Segoe UI, Malgun Gothic"
                           FontSize="10.5"/>
            </Grid>
        </StackPanel>
    </Border>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

$CardBorder      = $window.FindName("CardBorder")
$StatusDot       = $window.FindName("StatusDot")
$TitleText       = $window.FindName("TitleText")
$SwitchBtn         = $window.FindName("SwitchBtn")
$RefreshBtn        = $window.FindName("RefreshBtn")
$CloseBtn          = $window.FindName("CloseBtn")
$WeeklyLabelText   = $window.FindName("WeeklyLabelText")
$WeeklyPctText     = $window.FindName("WeeklyPctText")
$WeeklyTrack       = $window.FindName("WeeklyTrack")
$WeeklyFill        = $window.FindName("WeeklyFill")
$FiveHourLabelText = $window.FindName("FiveHourLabelText")
$FiveHourPctText   = $window.FindName("FiveHourPctText")
$FiveHourTrack   = $window.FindName("FiveHourTrack")
$FiveHourFill    = $window.FindName("FiveHourFill")
$ResetText       = $window.FindName("ResetText")
$BadgeText       = $window.FindName("BadgeText")

$script:Dock = New-Object WinEventDockController
$script:Dock.OffsetXDip = $script:State.OffsetX
$script:Dock.OffsetBottomDip = $script:State.OffsetBottom

# --- Quota Data State ---
$script:Groups = @()
$script:FetchJob = $null

function Render-CurrentGroup {
    if ($script:Groups.Count -eq 0) { return }
    if ($script:State.SelectedGroup -ge $script:Groups.Count) {
        $script:State.SelectedGroup = 0
    }
    $group = $script:Groups[$script:State.SelectedGroup]
    $shortName = Format-GroupShortName $group.name
    $TitleText.Text = (T "TitleFmt") -f $shortName

    $weekly = $group.buckets | Where-Object { $_.window -eq "weekly" } | Select-Object -First 1
    $fiveH  = $group.buckets | Where-Object { $_.window -eq "5h" } | Select-Object -First 1

    $trackWidth = 210.0
    if ($WeeklyTrack.ActualWidth -gt 20) { $trackWidth = $WeeklyTrack.ActualWidth }

    $wPct = if ($weekly) { [int][Math]::Round([double]$weekly.remaining_fraction * 100) } else { 100 }
    $fPct = if ($fiveH)  { [int][Math]::Round([double]$fiveH.remaining_fraction * 100) } else { 100 }

    $WeeklyPctText.Text = (T "RemainingFmt") -f $wPct
    $WeeklyPctText.Foreground = Get-PercentBrush $wPct
    $WeeklyFill.Width = [Math]::Max(0.0, [Math]::Round($trackWidth * ($wPct / 100.0)))
    $WeeklyFill.Background = Get-BarBrush $wPct

    $FiveHourPctText.Text = (T "RemainingFmt") -f $fPct
    $FiveHourPctText.Foreground = Get-PercentBrush $fPct
    $FiveHourFill.Width = [Math]::Max(0.0, [Math]::Round($trackWidth * ($fPct / 100.0)))
    $FiveHourFill.Background = Get-BarBrush $fPct

    $minPct = [Math]::Min($wPct, $fPct)
    if ($minPct -le 5) {
        $StatusDot.Fill = To-Brush "#EF4444"
    } elseif ($minPct -le 20) {
        $StatusDot.Fill = To-Brush "#F59E0B"
    } else {
        $StatusDot.Fill = To-Brush "#22C55E"
    }

    $wReset = if ($weekly -and $weekly.PSObject.Properties["reset_time"]) { Format-RemainingTime $weekly.reset_time } else { $null }
    $fReset = if ($fiveH -and $fiveH.PSObject.Properties["reset_time"]) { Format-RemainingTime $fiveH.reset_time } else { $null }

    if ($fPct -lt 100 -and $fReset) {
        $ResetText.Text = "🕒 $fReset"
    } elseif ($wReset) {
        $ResetText.Text = "🕒 $wReset"
    } elseif ($fReset) {
        $ResetText.Text = "🕒 $fReset"
    } else {
        $ResetText.Text = "🕒 $(T 'FullQuota')"
    }

    $tipLines = @()
    if ($wReset) { $tipLines += "$(T 'TipWeekly'): $wReset" }
    if ($fReset) { $tipLines += "$(T 'TipFiveHour'): $fReset" }
    $tipLines += "$(T 'TipUpdated'): $((Get-Date).ToString('HH:mm:ss'))"
    $CardBorder.ToolTip = ($tipLines -join "`n")
}

# --- Async Background Fetch ---
function Start-QuotaFetch {
    if ($null -ne $script:FetchJob) { return }
    if (-not (Test-Path $script:AgyPath)) {
        $ResetText.Text = T "NoCli"
        $StatusDot.Fill = To-Brush "#EF4444"
        return
    }

    $RefreshBtn.IsEnabled = $false
    $ps = [powershell]::Create()
    $null = $ps.AddScript({
        param($exePath)
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $exePath
        $psi.Arguments = "usage --json"
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
        $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8

        $proc = [System.Diagnostics.Process]::Start($psi)
        $stdout = $proc.StandardOutput.ReadToEnd()
        $stderr = $proc.StandardError.ReadToEnd()
        $proc.WaitForExit(15000) | Out-Null
        return [PSCustomObject]@{
            ExitCode = $proc.ExitCode
            Stdout   = $stdout
            Stderr   = $stderr
        }
    }).AddArgument($script:AgyPath)

    $handle = $ps.BeginInvoke()
    $script:FetchJob = [PSCustomObject]@{
        PS     = $ps
        Handle = $handle
    }
}

$pollTimer = New-Object System.Windows.Threading.DispatcherTimer
$pollTimer.Interval = [TimeSpan]::FromMilliseconds(200)
$pollTimer.Add_Tick({
    if ($null -eq $script:FetchJob) { return }
    if (-not $script:FetchJob.Handle.IsCompleted) { return }

    $job = $script:FetchJob
    $script:FetchJob = $null
    $RefreshBtn.IsEnabled = $true

    try {
        $res = $job.PS.EndInvoke($job.Handle) | Select-Object -First 1
        if ($res -and $res.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($res.Stdout)) {
            $json = $res.Stdout | ConvertFrom-Json
            if ($json.command -and $json.command.data -and $json.command.data.groups) {
                $script:Groups = @($json.command.data.groups)
                Render-CurrentGroup
            }
        } else {
            $ResetText.Text = T "FetchFailed"
            $StatusDot.Fill = To-Brush "#F59E0B"
        }
    } catch {
        $ResetText.Text = T "ParseError"
        $StatusDot.Fill = To-Brush "#EF4444"
    } finally {
        $job.PS.Dispose()
    }
})
$pollTimer.Start()

# Lightweight target watcher (only runs every 1.5s to detect Antigravity launch/exit)
$watchTimer = New-Object System.Windows.Threading.DispatcherTimer
$watchTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$watchTimer.Add_Tick({
    $current = $script:Dock.TargetHwnd
    if ($current -ne [IntPtr]::Zero -and [WinEventDockController]::IsWindow($current)) {
        $script:Dock.SyncNow($false)
        return
    }
    $found = Find-AntigravityWindow
    if ($found -ne $current) {
        $script:Dock.AttachTarget($found)
        if ($found -ne [IntPtr]::Zero) {
            Start-QuotaFetch
        }
    }
})

# Auto-refresh quota every 60s ONLY while the widget is actually visible (Antigravity active)
$autoTimer = New-Object System.Windows.Threading.DispatcherTimer
$autoTimer.Interval = [TimeSpan]::FromSeconds(60)
$autoTimer.Add_Tick({
    if ($script:Dock.IsShown) {
        Start-QuotaFetch
    }
})
$autoTimer.Start()

# --- Dragging (updates relative offset to Antigravity window) ---
$CardBorder.Add_MouseLeftButtonDown({
    param($s, $e)
    if ($e.ButtonState -eq [System.Windows.Input.MouseButtonState]::Pressed) {
        $script:Dock.IsDragging = $true
        try { $window.DragMove() } catch {}
        $script:Dock.IsDragging = $false

        $ox = 0.0
        $ob = 0.0
        if ($script:Dock.CaptureCurrentOffset([ref]$ox, [ref]$ob)) {
            $script:State.OffsetX = $ox
            $script:State.OffsetBottom = $ob
            Save-WidgetState
        }
    }
})

$SwitchBtn.Add_Click({
    if ($script:Groups.Count -gt 1) {
        $script:State.SelectedGroup = ($script:State.SelectedGroup + 1) % $script:Groups.Count
        Save-WidgetState
        Render-CurrentGroup
    }
})

$RefreshBtn.Add_Click({ Start-QuotaFetch })
$CloseBtn.Add_Click({
    $window.Close()
    $script:WpfApp.Shutdown()
})

# --- System Tray Icon ---
$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon = [System.Drawing.SystemIcons]::Application
$tray.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$itemToggle = $menu.Items.Add("")
$itemToggle.Add_Click({
    $script:Dock.ManuallyHidden = -not $script:Dock.ManuallyHidden
    $script:Dock.SyncNow($true)
})
$itemResetPos = $menu.Items.Add("")
$itemResetPos.Add_Click({
    $script:State.OffsetX = $script:DefaultOffsetX
    $script:State.OffsetBottom = $script:DefaultOffsetBottom
    $script:Dock.OffsetXDip = $script:DefaultOffsetX
    $script:Dock.OffsetBottomDip = $script:DefaultOffsetBottom
    $script:Dock.ManuallyHidden = $false
    Save-WidgetState
    $script:Dock.SyncNow($true)
})
$itemLang = $menu.Items.Add("")
$itemLang.Add_Click({
    $script:State.Lang = if ($script:State.Lang -eq "en") { "ko" } else { "en" }
    Save-WidgetState
    Apply-Language
})
$itemRefresh = $menu.Items.Add("")
$itemRefresh.Add_Click({ Start-QuotaFetch })
$menu.Items.Add("-") | Out-Null
$itemExit = $menu.Items.Add("")
$itemExit.Add_Click({
    $window.Close()
    $script:WpfApp.Shutdown()
})
$tray.ContextMenuStrip = $menu
$tray.Add_DoubleClick({
    $script:Dock.ManuallyHidden = -not $script:Dock.ManuallyHidden
    $script:Dock.SyncNow($true)
})

function Apply-Language {
    $WeeklyLabelText.Text   = T "WeeklyLabel"
    $FiveHourLabelText.Text = T "FiveHourLabel"
    $SwitchBtn.ToolTip      = T "SwitchTip"
    $RefreshBtn.ToolTip     = T "RefreshTip"
    $CloseBtn.ToolTip       = T "CloseTip"
    $tray.Text              = T "TrayText"
    $itemToggle.Text        = T "TrayToggle"
    $itemResetPos.Text      = T "TrayResetPos"
    $itemLang.Text          = T "TrayLang"
    $itemRefresh.Text       = T "TrayRefresh"
    $itemExit.Text          = T "TrayExit"
    if ($script:Groups.Count -gt 0) {
        Render-CurrentGroup
    } else {
        $TitleText.Text = (T "TitleFmt") -f "Gemini"
        $ResetText.Text = T "Loading"
    }
}
Apply-Language

$window.Add_Loaded({
    $helper = New-Object System.Windows.Interop.WindowInteropHelper($window)
    $script:Dock.SelfHwnd = $helper.Handle
    $found = Find-AntigravityWindow
    $script:Dock.AttachTarget($found)
    $watchTimer.Start()
    Start-QuotaFetch
})

$window.Add_Closing({
    $watchTimer.Stop()
    $pollTimer.Stop()
    $autoTimer.Stop()
    $script:Dock.Dispose()
    $tray.Visible = $false
    $tray.Dispose()
    Save-WidgetState
    try { $script:Mutex.ReleaseMutex(); $script:Mutex.Dispose() } catch {}
})

$script:WpfApp = New-Object System.Windows.Application
$script:WpfApp.ShutdownMode = [System.Windows.ShutdownMode]::OnExplicitShutdown
$window.Show()
$null = $script:WpfApp.Run()
