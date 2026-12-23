unit NtUtils.Processes.Create;

{
  Base definitions for various process creation techniques.
}

interface

uses
  Ntapi.WinNt, Ntapi.ntdef, Ntapi.Ntpsapi, Ntapi.ntseapi, Ntapi.ntmmapi,
  Ntapi.ntpebteb, Ntapi.ntrtl, Ntapi.ntioapi, Ntapi.WinUser, Ntapi.ntwow64,
  Ntapi.ntldr, Ntapi.ProcessThreadsApi, Ntapi.Versions, DelphiApi.Reflection,
  NtUtils;

type
  TNtxApplicationFormat = (
    paWin32,
    paNative,
    paCommandLine // Accepted by only some methods
  );

  TNtxCreateProcessFlags = set of (
    poOverrideArgv0,
    poSuspended,
    poInheritHandles,
    poBreakawayFromJob,
    poForceBreakaway, // Win 8.1+
    poInheritConsole,
    poUseWindowMode,
    poForceWindowTitle,
    poUseStdHandles,
    poRequireElevation,
    poRunAsInvokerOn,
    poRunAsInvokerOff,
    poIgnoreElevation,
    poNoZoneChecks,
    poLPAC, // Win 10 TH1+
    poUseProtection, // Win 8.1+
    poUseSessionId,
    poUseSafeOpenPromptOriginClaim, // Win 10 RS1+
    poDetectManifest
  );

  TNtxProcessInfoFields = set of (
    piProcessID,
    piThreadID,
    piProcessHandle,
    piThreadHandle,
    piFileHandle,
    piSectionHandle,
    piImageInformation,
    piImageBase,
    piPebAddress,
    piPebAddressWoW64,
    piTebAddress,
    piUserProcessParameters,
    piUserProcessParametersFlags,
    piManifest
  );

  TNtxProcessInfo = record
    ValidFields: TNtxProcessInfoFields;
    ClientId: TClientId;
    hxProcess: IHandle;
    hxThread: IHandle;
    hxFile: IHandle;
    hxSection: IHandle;
    ImageInformation: TSectionImageInformation;
    [DontFollow] ImageBaseAddress: Pointer;
    [DontFollow] PebAddressNative: PPeb;
    [DontFollow] PebAddressWoW64: PPeb32;
    [DontFollow] TebAddress: PTeb;
    [DontFollow] UserProcessParameters: PRtlUserProcessParameters;
    UserProcessParametersFlags: TRtlUserProcessFlags;
    Manifest: TMemory;
  end;

  TNtxCreateProcessMitigations = array [TPsMitigationOption] of
    TPsMitigationOptionState;

  TNtxCreateProcessOptions = record
    Application: String;
    ApplicationFormat: TNtxApplicationFormat;
    Flags: TNtxCreateProcessFlags;
    Parameters: String;
    CurrentDirectory: String;
    Desktop: String;
    Environment: IEnvironment;
    ProcessAttributes: IObjectAttributes;
    ThreadAttributes: IObjectAttributes;
    OwnerWindow: THwnd;
    WindowMode: TShowMode32;
    WindowTitle: String;
    DllPath: String;
    hxStdInput: IHandle;
    hxStdOutput: IHandle;
    hxStdError: IHandle;
    HandleList: TArray<IHandle>;
    [Access(TOKEN_CREATE_PROCESS or TOKEN_CREATE_PROCESS_EX)] hxToken: IHandle;
    [Access(PROCESS_CREATE_PROCESS)] hxParentProcess: IHandle;
    [Access(JOB_OBJECT_ASSIGN_PROCESS)] hxJob: IHandle;
    [Access(SECTION_MAP_EXECUTE)] hxSection: IHandle;
    [Access(DEBUG_PROCESS_ASSIGN)] hxDebugPort: IHandle;
    MemoryReserve: TArray<TPsMemoryReserve>;
    PriorityClass: TProcessPriorityClassValue;
    Mitigations: TNtxCreateProcessMitigations;
    MitigationsAudit: TNtxCreateProcessMitigations;
    ChildPolicy: TProcessChildFlags;   // Win 10 TH1+
    AppContainer: ISid;                // Win 8+
    Capabilities: TArray<TGroup>;      // Win 8+
    Protection: TProtectionLevel;      // Win 8.1+
    PackageFullName: String;           // Win 8.1+
    AppUserModeId: String;             // {PackageFamilyName}!{AppId}, Win 10 RS1+
    PackageBreakaway: TProcessDesktopAppFlags; // Win 10 RS2+
    LogonFlags: TProcessLogonFlags;
    Timeout: Int64;
    AdditionalFileAccess: TIoFileAccessMask;
    Domain, Username, Password: String;
    SessionId: TSessionId;
    SafeOpenPromptOriginClaimResult: TSeSafeOpenPromptExperienceResults;
    SafeOpenPromptOriginClaimPath: String;
  end;

  // A prototype for process creation routines
  TNtxCreateProcessMethod = function (
    const Options: TNtxCreateProcessOptions;
    out Info: TNtxProcessInfo
  ): TNtxStatus;

  TNtxSupportedCreateProcessOptions = (
    spoCommandLine,
    spoParameters,
    spoOverrideArgv0,
    spoCurrentDirectory,
    spoSuspended,
    spoInheritHandles,
    spoBreakawayFromJob,
    spoForceBreakaway,
    spoInheritConsole,
    spoRequireElevation,
    spoRunAsInvoker,
    spoIgnoreElevation,
    spoNoZoneChecks,
    spoEnvironment,
    spoObjectInherit,
    spoDesiredAccess,
    spoSecurity,
    spoOwnerWindow,
    spoWindowMode,
    spoWindowTitle,
    spoDllPath,
    spoStdHandles,
    spoDesktop,
    spoToken,
    spoParentProcess,
    spoJob,
    spoSection,
    spoDebugPort,
    spoHandleList,
    spoMemoryReserve,
    spoPriorityClass,
    spoMitigations,
    spoChildPolicy,
    spoLPAC,
    spoAppContainer,
    spoPackage,
    spoPackageBreakaway,
    spoAppUserModeId,
    spoProtection,
    spoLogonFlags,
    spoCredentials,
    spoSessionId,
    spoSafeOpenPromptOriginClaim,
    spoTimeout,
    spoAdditionalFileAccess,
    spoDetectManifest
  );

  TNtxCreateProcessOptionMode = (
    omOptional,
    omRequired
  );

  // Annotation for indicating supported options for a process creation routine
  SupportedOptionAttribute = class (TCustomAttribute)
    Option: TNtxSupportedCreateProcessOptions;
    Mode: TNtxCreateProcessOptionMode;
    constructor Create(
      Option: TNtxSupportedCreateProcessOptions;
      Mode: TNtxCreateProcessOptionMode = omOptional
    ); overload;

    constructor Create(
      Option: TNtxSupportedCreateProcessOptions;
      MinimalVersion: TWindowsVersion
    ); overload;
  end;

// Return an unsupported application path format error
function RtlxFailApplicationFormat(
  const Options: TNtxCreateProcessOptions
): TNtxStatus;

// Prepare an application path in the Win32 format
function RtlxDeriveApplicationWin32(
  const Options: TNtxCreateProcessOptions;
  out ApplicationWin32: String
): TNtxStatus;

// Prepare an application path in the Native format
function RtlxDeriveApplicationNative(
  const Options: TNtxCreateProcessOptions;
  out ApplicationNative: String
): TNtxStatus;

// Prepare a command line
function RtlxDeriveCommandLine(
  const Options: TNtxCreateProcessOptions
): String;

// Temporarily set or remove a compatibility layer to control elevation requests
function RtlxApplyCompatLayer(
  ForceOn: Boolean;
  ForceOff: Boolean;
  out Reverter: IDeferredOperation
): TNtxStatus;

// Register process creation with CSR and SxS using the embedded manifest.
// Note: use with the poDetectManifest flag; otherwise, the process will be
// registered without a manifest.
function CsrxRegisterProcessCreation(
  const Options: TNtxCreateProcessOptions;
  const Info: TNtxProcessInfo
): TNtxStatus;

implementation

uses
  Ntapi.ntstatus, Ntapi.ImageHlp, Ntapi.ntcsrapi, NtUtils.Environment,
  NtUtils.SysUtils, NtUtils.Files, NtUtils.Csr;

{$BOOLEVAL OFF}
{$IFOPT R+}{$DEFINE R+}{$ENDIF}
{$IFOPT Q+}{$DEFINE Q+}{$ENDIF}

{ SupportedOptionAttribute }

constructor SupportedOptionAttribute.Create(
  Option: TNtxSupportedCreateProcessOptions;
  Mode: TNtxCreateProcessOptionMode = omOptional
);
begin
  Self.Option := Option;
  Self.Mode := Mode;
end;

constructor SupportedOptionAttribute.Create(
  Option: TNtxSupportedCreateProcessOptions;
  MinimalVersion: TWindowsVersion
);
begin
  Self.Option := Option;
  Self.Mode := omOptional;
end;

{ Functions }

function RtlxFailApplicationFormat;
begin
  Result.Location := 'RtlxFailApplicationFormat';
  Result.LastCall.UsesInfoClass(Options.ApplicationFormat, icUse);
  Result.Status := STATUS_INVALID_PARAMETER;
end;

function RtlxDeriveApplicationWin32;
begin
  case Options.ApplicationFormat of
    paWin32:  ApplicationWin32 := Options.Application;
    paNative: ApplicationWin32 := RtlxNativePathToDosPath(Options.Application);
  else
    Result := RtlxFailApplicationFormat(Options);
    Exit;
  end;
  Result := NtxSuccess;
end;

function RtlxDeriveApplicationNative;
begin
  case Options.ApplicationFormat of
    paWin32:  ApplicationNative := RtlxDosPathToNativePath(Options.Application);
    paNative: ApplicationNative := Options.Application;
  else
    Result := RtlxFailApplicationFormat(Options);
    Exit;
  end;
  Result := NtxSuccess;
end;

function RtlxDeriveCommandLine;
begin
  case Options.ApplicationFormat of
    paWin32:
      Result := Options.Application;

    paNative:
      Result := RtlxNativePathToDosPath(Options.Application);

    paCommandLine:
      Exit(Options.Application);
  end;

  Result := '"' + Result + '"';

  if Options.Parameters <> '' then
    Result := Result + ' ' + Options.Parameters;
end;

function RtlxSetRunAsInvoker(
  Enable: Boolean;
  out Reverter: IDeferredOperation
): TNtxStatus;
var
  OldEnvironment: IEnvironment;
  Layer: String;
begin
  // Backup the existing environment
  Result := RtlxCreateEnvironment(OldEnvironment, True);

  if not Result.IsSuccess then
    Exit;

  if Enable then
    Layer := 'RunAsInvoker'
  else
    Layer := '';

  // Overwrite the compatibility layer
  Result := RtlxSetVariableEnvironment('__COMPAT_LAYER', Layer);

  // Revert to the old environment later
  if Result.IsSuccess then
    Reverter := Auto.Defer(
      procedure
      begin
        RtlxSetCurrentEnvironment(OldEnvironment);
      end
    );
end;

function RtlxApplyCompatLayer;
begin
  if ForceOn then
    Result := RtlxSetRunAsInvoker(True, Reverter)
  else if ForceOff then
    Result := RtlxSetRunAsInvoker(False, Reverter)
  else
    Result := NtxSuccess;
end;

function CsrxRegisterProcessCreation;
var
  Path: String;
  RequiredFields: TNtxProcessInfoFields;
  Manifest: TMemory;
begin
  RequiredFields := [piProcessHandle, piThreadHandle, piProcessID,
    piThreadID];

  if RtlOsVersionAtLeast(OsWin81) then
    Exclude(RequiredFields, piThreadHandle);

  if RequiredFields * Info.ValidFields <> RequiredFields then
  begin
    Result.Location := 'CsrxRegisterProcessCreation';
    Result.Status := STATUS_INVALID_PARAMETER;
    Exit;
  end;

  Result := RtlxDeriveApplicationWin32(Options, Path);

  if not Result.IsSuccess then
    Exit;

  // Use embedded manifest when found
  if piManifest in Info.ValidFields then
    Manifest := Info.Manifest
  else
    Manifest := Default(TMemory);

  // But allow the image to opt-out due to characteristics
  if (piImageInformation in Info.ValidFields) and
    BitTest(Info.ImageInformation.DllCharacteristics and
    IMAGE_DLLCHARACTERISTICS_NO_ISOLATION) then
    Manifest := Default(TMemory);

  // Send a message to CSR
  Result := CsrxRegisterProcessManifest(Info.hxProcess, Info.hxThread,
    Info.ClientId, Info.hxProcess, BASE_MSG_HANDLETYPE_PROCESS, Manifest, Path);
end;

end.
