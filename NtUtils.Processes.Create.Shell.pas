unit NtUtils.Processes.Create.Shell;

{
  The module provides support for process creation via Shell API
}

interface

uses
  Ntapi.ObjIdl, NtUtils, NtUtils.Processes.Create;

type
  TShlxCommandLineInfo = record
    Application: String;
    CommandLine: String;
    Parameters: String;
  end;

// Create a new process via ShellExecCmdLine
[SupportedOption(spoCommandLine)]
[SupportedOption(spoParameters)]
[SupportedOption(spoCurrentDirectory)]
[SupportedOption(spoRequireElevation)]
[SupportedOption(spoRunAsInvoker)]
[SupportedOption(spoWindowMode)]
function ShlxExecuteCmd(
  const Options: TNtxCreateProcessOptions;
  out Info: TNtxProcessInfo
): TNtxStatus;

// Create a new process via ShellExecuteExW
[SupportedOption(spoParameters)]
[SupportedOption(spoCurrentDirectory)]
[SupportedOption(spoSuspended)]
[SupportedOption(spoBreakawayFromJob)]
[SupportedOption(spoInheritConsole)]
[SupportedOption(spoRequireElevation)]
[SupportedOption(spoRunAsInvoker)]
[SupportedOption(spoNoZoneChecks)]
[SupportedOption(spoOwnerWindow)]
[SupportedOption(spoWindowMode)]
function ShlxExecute(
  const Options: TNtxCreateProcessOptions;
  out Info: TNtxProcessInfo
): TNtxStatus;

{ Other functions }

// Create a service provider for ICreatingProcess
function ShlxMakeCreatingProcessProvider(
  const Flags: TNtxCreateProcessFlags;
  [opt] InnerProvider: IServiceProvider = nil
): IServiceProvider;

// Parse a command line string into a program path and parameters
// Note that this function does not respect the current directory and requires
// the target file to exist.
function ShlxEvaluateSystemCommandTemplate(
  const CommandLine: String;
  out Info: TShlxCommandLineInfo
): TNtxStatus;

// Execute an application by AppID or AUMID
function ShlxExecuteAppsFolder(
  const AppId: String;
  RequireElevation: Boolean = False
): TNtxStatus;

implementation

uses
  Ntapi.WinError, Ntapi.ShellApi, Ntapi.WinUser, Ntapi.ObjBase,
  Ntapi.ProcessThreadsApi, NtUtils.Objects, NtUtils.Com;

{$BOOLEVAL OFF}
{$IFOPT R+}{$DEFINE R+}{$ENDIF}
{$IFOPT Q+}{$DEFINE Q+}{$ENDIF}

function ShlxExecuteCmd;
var
  CommandLine: String;
  ShowMode: TShowMode32;
  SeclFlags: TSeclFlags;
  RunAsInvoker: IDeferredOperation;
begin
  Info := Default(TNtxProcessInfo);

  // Allow running as invoker
  Result := RtlxApplyCompatLayer(
    poRunAsInvokerOn in Options.Flags,
    poRunAsInvokerOff in Options.Flags,
    RunAsInvoker
  );

  if not Result.IsSuccess then
    Exit;

  // Always set window mode to something
  if poUseWindowMode in Options.Flags then
    ShowMode := Options.WindowMode
  else
    ShowMode := TShowMode32.SW_SHOW_DEFAULT;

  SeclFlags := SECL_NO_UI or SECL_ALLOW_NONEXE;
  CommandLine := RtlxDeriveCommandLine(Options);

  // Request elevation
  if poRequireElevation in Options.Flags then
    SeclFlags := SeclFlags or SECL_RUNAS;

  Result.Location := 'ShellExecCmdLine';
  Result.HResult := ShellExecCmdLine(
    0,
    PWideChar(CommandLine),
    PWideChar(Options.CurrentDirectory),
    ShowMode,
    nil,
    SeclFlags
  );

  // No information about the new process is available
end;

type
  TCreatingProcessCallback = reference to function (
    [in] const cpi: ICreateProcessInputs
  ): HResult;

  TCreatingProcess = class (TAutoInterfacedObject, ICreatingProcess)
  private
    FCallback: TCreatingProcessCallback;
  public
    function OnCreating(
      [in] const cpi: ICreateProcessInputs
    ): HResult; stdcall;

    constructor Create(
      const Callback: TCreatingProcessCallback
    );
  end;

  TCreatingProcessProvider = class (TAutoInterfacedObject, IServiceProvider)
  private
    FCallback: TCreatingProcessCallback;
    FInnerProvider: IServiceProvider;
  public
    function QueryService(
      [in] const guidService: TGuid;
      [in] const riid: TIid;
      [out] out vObject
    ): HResult; stdcall;

    constructor Create(
      const Callback: TCreatingProcessCallback;
      [opt] const InnerProvider: IServiceProvider = nil
    );
  end;

constructor TCreatingProcess.Create;
begin
  inherited Create;
  FCallback := Callback;
end;

function TCreatingProcess.OnCreating;
begin
  if Assigned(cpi) and Assigned(FCallback) then
    Result := FCallback(cpi)
  else
    Result := E_INVALIDARG;
end;

constructor TCreatingProcessProvider.Create;
begin
  inherited Create;
  FCallback := Callback;
  FInnerProvider := InnerProvider;
end;

function TCreatingProcessProvider.QueryService;
begin
  if (guidService = SID_ExecuteCreatingProcess) and
    (riid = ICreatingProcess) then
  begin
    // Notify ShellExecuteEx that we want to adjust process creation flags
    ICreatingProcess(vObject) := TCreatingProcess.Create(FCallback);
    Result := S_OK;
  end
  else if Assigned(FInnerProvider) then
    // Forward the request further
    Result := FInnerProvider.QueryService(guidService, riid, vObject)
  else
    Result := E_NOINTERFACE;
end;

function ShlxMakeCreatingProcessProvider;
begin
  Result := TCreatingProcessProvider.Create(
    function (const cpi: ICreateProcessInputs): HResult
    var
      FlagsToAdd: TProcessCreateFlags;
    begin
      FlagsToAdd := 0;

      if poSuspended in Flags then
        FlagsToAdd := FlagsToAdd or CREATE_SUSPENDED;

      if poBreakawayFromJob in Flags then
        FlagsToAdd := FlagsToAdd or CREATE_BREAKAWAY_FROM_JOB;

      Result := cpi.AddCreateFlags(FlagsToAdd);
    end,
    InnerProvider
  );
end;

function ShlxExecute;
var
  ExecInfo: TShellExecuteInfoW;
  ApplicationWin32: String;
  RunAsInvoker: IDeferredOperation;
  CustomProvider: IServiceProvider;
begin
  Info := Default(TNtxProcessInfo);
  ExecInfo := Default(TShellExecuteInfoW);
  Result := RtlxDeriveApplicationWin32(Options, ApplicationWin32);

  if not Result.IsSuccess then
    Exit;

  ExecInfo.cbSize := SizeOf(TShellExecuteInfoW);
  ExecInfo.Wnd := Options.OwnerWindow;
  ExecInfo.Mask := SEE_MASK_NOASYNC or SEE_MASK_UNICODE or
    SEE_MASK_NOCLOSEPROCESS or SEE_MASK_FLAG_NO_UI;

  ExecInfo.FileName := PWideChar(ApplicationWin32);
  ExecInfo.Parameters := PWideChar(Options.Parameters);
  ExecInfo.Directory := PWideChar(Options.CurrentDirectory);

  // Always set window mode to something
  if poUseWindowMode in Options.Flags then
    ExecInfo.Show := Options.WindowMode
  else
    ExecInfo.Show := TShowMode32.SW_SHOW_DEFAULT;

  // SEE_MASK_NO_CONSOLE is opposite to CREATE_NEW_CONSOLE
  if poInheritConsole in Options.Flags then
    ExecInfo.Mask := ExecInfo.Mask or SEE_MASK_NO_CONSOLE;

  if poNoZoneChecks in Options.Flags then
    ExecInfo.Mask := ExecInfo.Mask or SEE_MASK_NOZONECHECKS;

  // Suspend & breakaway require controlling the nested CreateProcess
  if [poSuspended, poBreakawayFromJob] * Options.Flags <> [] then
  begin
    CustomProvider := ShlxMakeCreatingProcessProvider(Options.Flags);
    ExecInfo.Mask := ExecInfo.Mask or SEE_MASK_FLAG_HINST_IS_SITE;
    ExecInfo.hInstApp := UIntPtr(CustomProvider);
  end;

  // Request elevation
  if poRequireElevation in Options.Flags then
    ExecInfo.Verb := 'runas';

  // Allow running as invoker
  Result := RtlxApplyCompatLayer(
    poRunAsInvokerOn in Options.Flags,
    poRunAsInvokerOff in Options.Flags,
    RunAsInvoker
  );

  if not Result.IsSuccess then
    Exit;

  Result.Location := 'ShellExecuteExW';
  Result.Win32Result := ShellExecuteExW(ExecInfo);

  if not Result.IsSuccess then
    Exit;

  // We only conditionally get a handle to the process.
  if ExecInfo.hProcess <> 0 then
  begin
    Include(Info.ValidFields, piProcessHandle);
    Info.hxProcess := Auto.CaptureHandle(ExecInfo.hProcess);
  end;
end;

function ShlxEvaluateSystemCommandTemplate;
var
  ApplicationBuffer, CommandLineBuffer, ParametersBuffer: PWideChar;
  ApplicationDeallocator, CommandLineDeallocator, ParametersDeallocator:
    IDeferredOperation;
begin
  Result.Location := 'SHEvaluateSystemCommandTemplate';
  Result.HResult := SHEvaluateSystemCommandTemplate(PWideChar(CommandLine),
    ApplicationBuffer, CommandLineBuffer, ParametersBuffer);

  if not Result.IsSuccess then
    Exit;

  ApplicationDeallocator := DeferCoTaskMemFree(ApplicationBuffer);
  CommandLineDeallocator := DeferCoTaskMemFree(CommandLineBuffer);
  ParametersDeallocator := DeferCoTaskMemFree(ParametersBuffer);

  Info.Application := String(ApplicationBuffer);
  Info.CommandLine := String(CommandLineBuffer);
  Info.Parameters := String(ParametersBuffer);
end;

function ShlxExecuteAppsFolder;
var
  ExecInfo: TShellExecuteInfoW;
begin
  ExecInfo := Default(TShellExecuteInfoW);
  ExecInfo.cbSize := SizeOf(TShellExecuteInfoW);
  ExecInfo.Mask := SEE_MASK_NOASYNC or SEE_MASK_UNICODE or
    SEE_MASK_FLAG_NO_UI;
  ExecInfo.FileName := PWideChar('shell:AppsFolder\' + AppId);

  if RequireElevation then
    ExecInfo.Verb := 'runas';

  Result.Location := 'ShellExecuteExW';
  Result.Win32Result := ShellExecuteExW(ExecInfo);
end;

end.
