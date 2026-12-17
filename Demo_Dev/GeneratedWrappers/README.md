# GeneratedWrappers - what ShimGen actually produces

Three wrappers for the same host class (`TDemoHost` from
`Tools\ScriptEditor\ZSynEditDemoHost.pas`), each produced by a different code
path of the generator. They serve as reference output: after a change to
`Z.PascalScript.WrapperGen.pas` or `ShimGenCore.pas`, diff these files to see
the host-facing surface the generator is expected to emit.

```text
TDemoHostSyncWrapper.pas               sync import, the path the console smoke uses
TDemoHostJobWrapper.pas                import driven by TShimGenJob (background thread)
Z.PascalScript.TDemoHostGuiWrapper.pas import of the same class started from the GUI
```

All three satisfy the same contract, which the smoke test asserts:

- a `TGeneratedHost` object with one `Gen_<Class>_<Method>_<n>` method per member;
- a `RegisterGeneratedHost(ARegistry)` procedure;
- one `AddClass('TDemoHost', 'TObject', ...)` line plus `AddMethodSimple`
  registrations.

Nothing here participates in a build: they are text output, not compiled units.

## Regenerating them

```powershell
# sync path: the smoke program does exactly this, output goes to tst\tmp
Bin\ShimGenSmoke.exe

# background job path, same request, also under tst\tmp
Bin\JobProbe.exe

# GUI path: start the tool with a source file, pick the class, press Import
Bin\ShimGenLaz.exe Tools\ScriptEditor\ZSynEditDemoHost.pas
Bin\ShimGenDelphi.exe Tools\ScriptEditor\ZSynEditDemoHost.pas
```

`Bin\ShimGenPerf.exe TForm` additionally generates a wrapper for the whole VCL
`TForm` class (about 630 KB). That one is deliberately not checked in: it is a
performance sample, reproducible in seconds, and far too large to read.
