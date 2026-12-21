# nixcreative

Nix modules for declaring creative tools on a workstation and generative-media workloads in a
cluster. The package plane selects desktop applications (DAW, vector, raster, 3D) and installs the
corresponding packages on NixOS or Home Manager, or publishes the resolved package names for an
Arch-family host. The cluster plane declares applications that serve model weights as workloads in
the [nixk3s][nixk3s] application grammar, together with a catalogue of the speech models those
applications serve.

The repository holds three data catalogues:

- `lib/creative.nix` — desktop tools, each mapped to an Arch package name and a nixpkgs attribute;
- `lib/applications.nix` — cluster applications: ports, directories, GPU need, authentication and
  probe settings;
- `lib/voices.nix` — speech models, their size, device need, cloning capability, licence position
  and source repository.

## Family inputs and outputs

`flake.nix` takes two non-nixpkgs inputs: `nixidy`, the external renderer, and `nixk3s`, a
repository from the same `nix*` family.

| Input | Used for |
|---|---|
| `nixidy` | The renderer that turns a module configuration into a GitOps environment. It is used only by `checks.*`; the exported cluster module does not close over it. |
| `nixk3s` | The application grammar (`nixk3s.apps`) and the shared consumer factory (`nixk3s.lib.mkConsumerModule`) from which this repository's cluster module is built. |

No sibling `nix*` repository lists this repository as a flake input. The package plane takes no
flake input other than `nixpkgs`.

The Arch backend publishes `nixcreative.archPackages` and `nixcreative.aurPackages` for a host
reconciler; the option descriptions name the receiving paths `nixarch.packages.pacman` and
`nixarch.packages.aur`. The cluster plane requires the nixk3s grammar to be imported alongside it,
and a consumer names its own graphics-device resource through `nixk3s.appPlatform.gpuResourceName`.

## Flake outputs

| Output | File | Purpose |
|---|---|---|
| `nixosModules.nixcreative` | `modules/nixcreative.nix` | Platform-neutral policy module only; computes selections and package lists. |
| `nixosModules.default`, `nixosModules.install` | `modules/nixos.nix` | Installs resolved packages through `environment.systemPackages` and emits warnings for unmapped or stale entries. |
| `homeManagerModules.nixcreative`, `homeManagerModules.default`, `homeManagerModules.install` | `home/nixcreative.nix` | Installs resolved packages through `home.packages` and emits the same warnings. |
| `homeManagerModules.blender-mcp` | `home/blender-mcp.nix` | Per-user setup for the official Blender MCP extension and its Codex entry. |
| `homeManagerModules.ccti` | `home/ccti.nix` | Per-user XDG desktop entry and scalable SVG icon for `ccti`. |
| `systemManagerModules.nixcreative`, `systemManagerModules.default`, `systemManagerModules.install` | `modules/arch.nix` | Imports the policy module and publishes package-name lists; installs nothing itself. |
| `nixidyModules.nixcreative`, `nixidyModules.default` | `modules/cluster.nix` | Cluster plane: declares applications into `nixk3s.apps`. |
| `lib.catalogue` | `lib/creative.nix` | The desktop-tool catalogue, as data. |
| `lib.applications` | `lib/applications.nix` | The cluster-application catalogue, as data (`applications`). |
| `lib.voices` | `lib/voices.nix` | The voice-model catalogue, as data (`voices`). |
| `checks.<system>.*` | `checks/` | Evaluation and rendering checks (see below). |
| `formatter.<system>` | `flake.nix` | `nixfmt-rfc-style`. |

`checks` and `formatter` are declared for `x86_64-linux` and `aarch64-linux`. The two cluster
checks are additionally restricted to `x86_64-linux`, because each builds a real nixidy
environment.

## Usage

### Package plane

The module is available as the flake input `nixcreative`. Every selection group defaults to the
empty list.

```nix
{
  imports = [ inputs.nixcreative.nixosModules.default ];

  nixcreative = {
    daw = [ "qtractor" ];
    vector = [ "inkscape" ];
    raster = [ "krita" ];
    "3d" = [ "blender" ];
  };
}
```

On Home Manager, import `inputs.nixcreative.homeManagerModules.default` instead; the selection
options are identical.

On Arch/CachyOS through system-manager, the module only publishes lists:

```nix
{
  imports = [ inputs.nixcreative.systemManagerModules.default ];

  nixarch.packages.pacman = config.nixcreative.archPackages;
  nixarch.packages.aur = config.nixcreative.aurPackages;
}
```

### Blender MCP

The system side adds the runtime dependency that Blender's extension manager imports. The per-user
side installs and enables the official extension and writes a managed Codex block.

```nix
# System plane (NixOS or Arch selection module).
{
  nixcreative."3d" = [ "blender" ];
  nixcreative.blender.mcp.enable = true;
}

# Home Manager plane.
{
  imports = [ inputs.nixcreative.homeManagerModules.blender-mcp ];

  nixcreative.blender.mcp = {
    enable = true;
    blenderBinary = "/usr/bin/blender";
    uvxBinary = "/usr/bin/uvx";
    codex.binary = "/usr/bin/codex";
  };
}
```

`lib/blender-mcp.nix` pins extension version `1.0.0`, its archive URL and hash, the server source
commit `03004fd0216bfe5e0a3d9ac9b47d5efadc3d78c4`, Python MCP SDK version `1.29.1`, and the Arch
runtime package `python-cattrs`.

### Cluster plane

The grammar module must be imported alongside this one. The example below declares one instance of
each catalogued application.

```nix
{
  imports = [
    inputs.nixk3s.nixidyModules.apps
    inputs.nixcreative.nixidyModules.default
  ];

  # The cluster's own name for its graphics-device resource.
  nixk3s.appPlatform.gpuResourceName = "example.com/example-device";

  nixcreative.clusterPlatform = {
    namespace = "example-generative";
    project = "example-project";
  };

  nixcreative.applications.example-graphs = {
    app = "comfyui";
    version = "0.0.0";
    createNamespace = true;
    exposure = "nb";
    slot = 12;
    scaling = "scale-to-zero";
    wake = "sablier";
    state.models.hostPath = "/example/weights";
    state.home = {
      hostPath = "/example/state/graphs";
      hostPathType = "DirectoryOrCreate";
    };
    state.output.hostPath = "/example/renders";
    resources.requests.memory = "1Gi";
    resources.limits.memory = "2Gi";
    env.HSA_OVERRIDE_GFX_VERSION = "0.0.0";
    hook = {
      configMap = "example-pre-start";
      installerImage = "busybox:stable@sha256:0000000000000000000000000000000000000000000000000000000000000000";
    };
  };

  nixcreative.applications.example-narration = {
    app = "kokoro";
    version = "0.0.0";
    namespace = "example-voice";
    createNamespace = true;
    state.voices = {
      hostPath = "/example/state/voices";
      hostPathType = "DirectoryOrCreate";
    };
  };

  nixcreative.applications.example-cloning = {
    app = "chatterbox";
    image = "registry.example.com/example-org/example-cloning:0.0.0@sha256:1111111111111111111111111111111111111111111111111111111111111111";
    namespace = "example-voice";
    state.cache = {
      hostPath = "/example/state/cloning-cache";
      hostPathType = "DirectoryOrCreate";
    };
    state.reference = {
      hostPath = "/example/state/cloning-reference";
      hostPathType = "DirectoryOrCreate";
    };
    state.voices = {
      hostPath = "/example/state/cloning-voices";
      hostPathType = "DirectoryOrCreate";
    };
  };
}
```

## Options

### Package plane — `nixcreative.*`

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixcreative.daw` | list of `enum [ "qtractor" ]` | `[ ]` | Selected digital-audio-workstation tools. |
| `nixcreative.vector` | list of `enum [ "inkscape" ]` | `[ ]` | Selected vector-illustration tools. |
| `nixcreative.raster` | list of `enum [ "krita" "ccti" ]` | `[ ]` | Selected raster and painting tools. |
| `nixcreative."3d"` | list of `enum [ "blender" ]` | `[ ]` | Selected 3D creation tools. |
| `nixcreative.selected` | list of attribute set (read-only, internal) | computed | Resolved catalogue entries for every selection group. |
| `nixcreative.archPackages` | list of string (read-only) | computed | pacman package names for selected non-AUR entries; also includes `python-cattrs` when `nixcreative.blender.mcp.enable` is true. |
| `nixcreative.aurPackages` | list of string (read-only) | computed | AUR package names for selected entries whose catalogue entry sets `aur = true`. |
| `nixcreative.nixosPackages` | list of string (read-only) | computed | Dotted nixpkgs attribute names for selected entries with a non-null `nixpkgs`. |
| `nixcreative.unavailableOnNixos` | list of string (read-only) | computed | Arch names of selected entries whose catalogue entry has `nixpkgs = null`. |

### Blender MCP — `nixcreative.blender.mcp.*`

These options are declared in `modules/blender-mcp-options.nix`, which `modules/nixcreative.nix`
imports.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixcreative.blender.mcp.enable` | bool | `false` | Enable the official Blender Lab MCP integration. On the system plane, adds `python-cattrs` to `archPackages`. |
| `nixcreative.blender.mcp.blenderBinary` | string | `"blender"` | Blender command used by the per-user setup service. |
| `nixcreative.blender.mcp.uvxBinary` | string | `"uvx"` | `uvx` command written into the MCP client configuration. |
| `nixcreative.blender.mcp.host` | `enum [ "localhost" "127.0.0.1" ]` | `"127.0.0.1"` | Loopback address used by Blender's MCP bridge. Non-loopback values are rejected by the type. |
| `nixcreative.blender.mcp.port` | port | `9876` | Local TCP port used by the MCP bridge. |
| `nixcreative.blender.mcp.codex.enable` | bool | `true` | Register the pinned server in Codex's MCP configuration. |
| `nixcreative.blender.mcp.codex.binary` | string | `"codex"` | Codex command used to validate the managed configuration block. |
| `nixcreative.blender.mcp.codex.configPath` | null or string | `null` | Codex `config.toml` path; `null` resolves to `~/.codex/config.toml`. |
| `nixcreative.blender.mcp.codex.startupTimeoutSeconds` | positive integer | `60` | Time allowed for `uvx` to start the pinned MCP server. |
| `nixcreative.blender.mcp.codex.toolTimeoutSeconds` | positive integer | `300` | Maximum duration of one Blender MCP tool call. |

### ccti desktop entry — `nixcreative.ccti.desktopEntry.*`

These options are declared in `home/ccti.nix`.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixcreative.ccti.desktopEntry.enable` | bool | `false` | Write the XDG `.desktop` entry and scalable SVG icon for `ccti`. |
| `nixcreative.ccti.desktopEntry.exec` | string | `"ccti"` | Command written to `Exec=` in `ccti.desktop`. |

### Cluster plane — `nixcreative.clusterPlatform.*`

These options come from the shared nixk3s consumer factory and are required when a workload is
declared.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixcreative.clusterPlatform.namespace` | string | required | Namespace used by declarations that do not set their own. |
| `nixcreative.clusterPlatform.project` | string | required | Delivery project used by declarations that do not set their own. |

### Cluster declarations — `nixcreative.applications.<name>.*`

`<name>` is a name of your choosing. `nixcreative.applications` is an attribute set of submodules;
declaring an attribute declares one workload.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixcreative.applications.<name>.app` | `enum [ "comfyui" "kokoro" "chatterbox" ]` | required | Which catalogue entry this declaration instantiates. |
| `nixcreative.applications.<name>.enable` | bool | `true` | Whether to render the workload. |
| `nixcreative.applications.<name>.version` | null or string | `null` | Tag applied to the catalogue's image repository. Not defaulted. |
| `nixcreative.applications.<name>.image` | null or string | `null` | Whole image reference, overriding the catalogue repository and the version. |
| `nixcreative.applications.<name>.namespace` | string | `config.nixcreative.clusterPlatform.namespace` | Namespace the workload lands in. |
| `nixcreative.applications.<name>.createNamespace` | bool | `false` | Whether this workload anchors its namespace. Exactly one workload may anchor a given namespace. |
| `nixcreative.applications.<name>.project` | string | `config.nixcreative.clusterPlatform.project` | Delivery project for the Application. |
| `nixcreative.applications.<name>.slot` | null or unsigned integer | `null` | Position in the fleet's ordered identity space. Two workloads may not share a slot. |
| `nixcreative.applications.<name>.exposure` | `enum [ "internal" "nb" "public" ]` | `"internal"` | Exposure class. |
| `nixcreative.applications.<name>.scaling` | `enum [ "always" "scale-to-zero" ]` | `"always"` | Whether the workload may idle to zero replicas. |
| `nixcreative.applications.<name>.wake` | null or `enum [ "keda" "sablier" ]` | `null` | Front that wakes a scale-to-zero workload. |
| `nixcreative.applications.<name>.adopt` | bool | `false` | Render with server-side apply and server-side diff, for taking over an existing object. |
| `nixcreative.applications.<name>.state` | attribute set of submodule | `{ }` | Backing for each directory the catalogue entry uses; the keys must match the catalogue entry's `state` keys exactly. |
| `nixcreative.applications.<name>.state.<dir>.claim` | null or string | `null` | Existing PersistentVolumeClaim name. |
| `nixcreative.applications.<name>.state.<dir>.hostPath` | null or string | `null` | Directory on the node. |
| `nixcreative.applications.<name>.state.<dir>.hostPathType` | string | `"Directory"` | hostPath type used when a node path backs the directory. |
| `nixcreative.applications.<name>.state.<dir>.readOnly` | bool | `false` | Mount the directory read-only. |
| `nixcreative.applications.<name>.state.<dir>.volumeName` | null or string | `null` | Volume name used in the rendered manifest, when it must differ from the catalogue key. |
| `nixcreative.applications.<name>.resources` | submodule | `{ }` | Scheduler requests and limits for this deployment. |
| `nixcreative.applications.<name>.resources.requests` | attribute set of string | `{ }` | Compute the scheduler must find before placing the pod. |
| `nixcreative.applications.<name>.resources.limits` | attribute set of string | `{ }` | Ceilings for the workload's container. |
| `nixcreative.applications.<name>.env` | attribute set of string | `{ }` | Environment merged over the catalogue's environment. |
| `nixcreative.applications.<name>.envFromSecrets` | list of string | `[ ]` | Secrets loaded wholesale, by name. |
| `nixcreative.applications.<name>.args` | list of string | `[ ]` | Arguments appended to the catalogue's arguments. |
| `nixcreative.applications.<name>.hook` | submodule | `{ }` | Values that fill the catalogue entry's start-up hook point. |
| `nixcreative.applications.<name>.hook.configMap` | null or string | `null` | Name of an existing ConfigMap holding the start-up script. |
| `nixcreative.applications.<name>.hook.installerImage` | null or string | `null` | Image that copies the script into place and makes it executable. |

### Cluster reports — `nixcreative.*`

All four are read-only and computed from the declared workloads and the catalogues.

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixcreative.clusterDeviceTenants` | list of string | computed | Declaration names whose catalogue entry has `gpu = true`. |
| `nixcreative.clusterVoices` | attribute set of (list of string) | computed | Declaration name to the voice-model keys it serves. Workloads that serve no named model are absent. |
| `nixcreative.voiceLicenceReview` | attribute set of string | computed | Every catalogued model whose `licence.commercialUse` is not `"yes"`, mapped to its licence caveat. |
| `nixcreative.clusterSlots` | attribute set of unsigned integer | computed | Declaration name to slot, supplied by the shared consumer factory. |

## Catalogues

### Desktop tools — `lib/creative.nix`

| Group | Entry | `arch` | `nixpkgs` | `aur` | Description |
|---|---|---|---|---|---|
| `daw` | `qtractor` | `qtractor` | `qtractor` | `false` | Lightweight multitrack audio/MIDI recorder and sequencer, JACK-native. |
| `vector` | `inkscape` | `inkscape` | `inkscape` | `false` | SVG illustration and vector asset creation. |
| `raster` | `krita` | `krita` | `krita` | `false` | Raster artwork and digital painting. |
| `raster` | `ccti` | `ccti` | `null` | `true` | ComfyUI image chat with inline terminal rendering. |
| `3d` | `blender` | `blender` | `blender` | `false` | 3D creation suite and compositor for motion visuals. |

### Cluster applications — `lib/applications.nix`

| Key | Image | Port | GPU | Serves | Authenticates | State directories | `mustExist` | Hook | `outputState` | Readiness |
|---|---|---|---|---|---|---|---|---|---|---|
| `comfyui` | `yanwk/comfyui-boot` | 8188 | yes | none | no | `models`, `home`, `output` | `models`, `output` | `pre-start` at `/root/user-scripts/pre-start.sh` in `home` | `output` | `/`, every 5 s, 180 failures |
| `kokoro` | `ghcr.io/remsky/kokoro-fastapi-cpu` | 8880 | no | `kokoro-82m` | no | `voices` | none | none | none | `/health`, every 3 s, 60 failures |
| `chatterbox` | `null` (no published image) | 8004 | yes | `chatterbox` | no | `cache`, `reference`, `voices` | none | none | none | `/`, every 5 s, 120 failures |

The catalogue also records each entry's environment and arguments. `comfyui` sets
`CLI_ARGS = "--listen 0.0.0.0 --output-directory /images-out"`; the two voice entries set neither.

### Voice models — `lib/voices.nix`

| Key | Name | `hfRepo` | `parameters` | `needsGpu` | `voiceCloning` | `commercialUse` (as recorded) |
|---|---|---|---|---|---|---|
| `kokoro-82m` | Kokoro | `hexgrad/Kokoro-82M` | 82M | `false` | `false` | `yes` |
| `supertonic-3` | Supertonic 3 | `Supertone/supertonic-3` | ~99M across the public ONNX assets | `false` | `false` | `conditional` |
| `chatterbox` | Chatterbox | `ResembleAI/chatterbox` | 500M | `false` | `true` | `yes` |
| `chatterbox-nano` | Chatterbox Nano | `ResembleAI/chatterbox-nano` | 110M | `false` | `true` | `yes` |
| `qwen3-tts-0.6b` | Qwen3-TTS 12Hz 0.6B | `Qwen/Qwen3-TTS-12Hz-0.6B-Base` | 0.6B | `true` | `true` | `yes` |
| `voxcpm2` | VoxCPM2 | `openbmb/VoxCPM2` | 2B | `true` | `true` | `yes` |
| `gepard-1.0` | Gepard 1.0 | `nineninesix/gepard-1.0` | ~555.7M total (backbone ~500M) | `true` | `true` | `conditional` |
| `omnivoice` | OmniVoice | `k2-fsa/OmniVoice` | `null` (`unverified`) | `true` | `true` | `no` |
| `fish-s2-pro` | Fish Audio S2 Pro | `fishaudio/s2-pro` | 4.4B total (4B + 400M) | `true` | `null` (`unverified`) | `no` |
| `higgs-tts-3` | Higgs TTS 3 | `bosonai/higgs-tts-3-4b` | ~4B | `true` | `true` | `no` |
| `xtts-v2` | XTTS-v2 | `coqui/XTTS-v2` | `null` (`unverified`) | `null` (`unverified`) | `true` | `no` |
| `bark` | Bark | `suno/bark` | three stacked models at 80M/300M each | `null` (`unverified`) | `false` | `yes` |

Each entry also carries its upstream URL, licence name, optional SPDX identifier, caveat,
`gated` flag, `unverified` notes, source URLs and a note. `fish-s2-pro` is the only entry with
`gated = true`. No absolute path appears in this file; `checks/voices-eval.nix` enforces that.

## Checks and tests

`nix flake check` evaluates the `checks` output and builds the checks that apply to the current
system.

| Check | Systems | What it verifies |
|---|---|---|
| `checks.<system>.catalogue-eval` | all | Evaluates `modules/nixcreative.nix` with `evalModules`: an empty selection resolves to nothing; each group resolves its catalogue name; `ccti` routes to `aurPackages` and `unavailableOnNixos`; enabling the Blender MCP adds `python-cattrs`; the groups compose; Arch and AUR lists do not overlap; an uncatalogued name in each group is rejected at evaluation time. |
| `checks.<system>.blender-mcp-home-eval` | all | Evaluates `home/blender-mcp.nix` against a minimal Home Manager option surface and asserts the staged add-on, the retrying setup service, the extension install command, and the pinned Codex server/config values. A build step checks both scripts with the shell parser, executes the setup script (expecting its retry status), inspects the add-on manifest, runs the registration twice against an existing `config.toml`, and parses the result as TOML. |
| `checks.<system>.ccti-home-eval` | all | Evaluates `home/ccti.nix` against a minimal Home Manager stub in three cases (disabled default, enabled default `exec`, custom `exec`), then validates the rendered `.desktop` keys and `.svg` structure with Python. |
| `checks.<system>.backends-eval` | all | Evaluates the NixOS (`modules/nixos.nix`), Home Manager (`home/nixcreative.nix`), and Arch (`modules/arch.nix`) backends against minimal host-option stubs with a fake package set: empty selections install nothing, all four nixpkgs-backed tools resolve, an AUR-only tool warns and is not installed, and a throwing nixpkgs alias warns as stale while other tools still install. Also forces `.name` for every non-null `nixpkgs` attribute in `lib/creative.nix` against the locked nixpkgs. |
| `checks.<system>.voices-eval` | all | Checks the voice catalogue as data: required fields, unique names, at least one `https://` source per entry, `owner/name` repository ids, the two-way `unverified` rule, the three-valued `commercialUse` judgement with a mandatory caveat, no absolute path anywhere, and the seam with `lib/applications.nix` (every served model exists; a model with `needsGpu = true` is served only by an application with `gpu = true`). |
| `checks.x86_64-linux.cluster-eval` | `x86_64-linux` | Renders `examples/all/values.nix` through the real nixidy environment and nixk3s grammar. Asserts the control surface renders, every declaration reaches `nixk3s.apps`, ports, image handling, state backing, hook construction, volume renaming, device reports, voice reports and licence review, and that each documented refusal and warning fires on a declaration with exactly one thing wrong. |
| `checks.x86_64-linux.cluster-render` | `x86_64-linux` | Builds the nixidy environment and reads the rendered YAML with `yq`: rendered app set, container ports, `Recreate` strategy, replica counts, GPU label and device requests, resources, mount order, hostPath and claim backings, output routing, hook init container, image tags and digests, probes, Services, namespaces, adoption options, and the absence of a device in the narration workload. |

The repository's own verification scripts are not flake checks and are not run by `nix flake check`.
They read the catalogues through `nix eval` and query external sources:

```sh
./experiments/verify-packages.sh
./experiments/verify-voices.sh [model-key]
```

`verify-packages.sh` checks every `arch` name against a local pacman database (skipping that half
when pacman is absent and skipping AUR names) and every `nixpkgs` attribute by forcing `.name`
against the flake's locked nixpkgs. `verify-voices.sh` checks each model's repository id, licence
tag, agreement gate, anonymous file response and upstream activity. Both exit non-zero on a
disagreement; a skip is not counted as a pass.

CI is defined in `.ci/ccid.toml` and `.ci/jobs.json` and runs through `.ci/run-cached.sh` on a
Forgejo runner labelled `linux`. The default check selection is `native,list`; `eval` can be
selected as well. `native` builds the native checks, `eval` evaluates every declared system without
building it, and `list` reports the available checks. The Forgejo Actions workflow at
`.forgejo/workflows/ci.yml` is generated from the same configuration.

## Repository layout

| Path | Purpose |
|---|---|
| `flake.nix` | Inputs, outputs, supported systems and `checks`. |
| `lib/creative.nix` | Desktop-tool catalogue. |
| `lib/applications.nix` | Cluster-application catalogue. |
| `lib/voices.nix` | Voice-model catalogue. |
| `lib/blender-mcp.nix` | Pinned Blender MCP version, archive, server commit and Python dependency. |
| `modules/nixcreative.nix` | Selection options and the computed package lists. |
| `modules/nixos.nix` | NixOS install backend. |
| `modules/arch.nix` | Arch/system-manager list-publishing backend. |
| `modules/blender-mcp-options.nix` | `nixcreative.blender.mcp.*` options. |
| `modules/cluster.nix` | Cluster-plane module built on the nixk3s consumer factory. |
| `home/nixcreative.nix` | Home Manager install backend. |
| `home/blender-mcp.nix` | Per-user Blender MCP setup service and Codex registration. |
| `home/ccti.nix` | Per-user XDG desktop entry and scalable SVG icon for `ccti`. |
| `checks/` | The seven checks listed above. |
| `examples/all/values.nix` | Placeholder values used by the two cluster checks. Nothing in it is real. |
| `experiments/` | `verify-packages.sh`, `verify-voices.sh`, and `open-questions.md` (candidates that could not be established). |
| `studies/` | Findings that changed a catalogue field, a guard, or a decision. |
| `.ci/` | ccid check selection and the cached CI runner. |
| `.forgejo/workflows/ci.yml` | Generated Forgejo Actions adapter. |

## Platform support

- **NixOS** — `nixosModules.default` installs resolved nixpkgs attributes through
  `environment.systemPackages`. An attribute that no longer evaluates is reported as a warning and
  skipped, rather than failing the whole evaluation.
- **Home Manager** — `homeManagerModules.default` installs the same resolved attributes through
  `home.packages`, with the same warning behaviour.
- **Arch/CachyOS (system-manager)** — `systemManagerModules.default` installs nothing; it publishes
  `nixcreative.archPackages` and `nixcreative.aurPackages` for the host's reconciler.
- **Cluster** — `nixidyModules.default` requires the nixk3s application grammar and a consumer-named
  device resource; it renders through nixidy.

## Licence

Outbound licence is `MIT OR Apache-2.0`. See `LICENSE-MIT` and `LICENSE-APACHE`; every source file carries `SPDX-License-Identifier: MIT OR Apache-2.0`.

[nixk3s]: https://github.com/corbet-nix/nixk3s-corbet-ch
