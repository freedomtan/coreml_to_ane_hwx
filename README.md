# coreml_to_ane_hwx
a quick and dirty little program to convert Apple CoreML model to ANE hwx file

# CoreML model
CoreML format is publicly available, https://apple.github.io/coremltools/mlmodel/index.html

# HWX
HWX is a proprietary modified Mach-O file format to pass models to AppleH11ANEInterface, an I/O Kit kernel driver in macOS and iOS when Apple Neural Engine is available.

# How to use this little program

## Quick Start

Simply `make` it on macOS either x86_64 or Apple Silicon machines. YES, Apple ships ANE related x86_64 binaries on machines without ANE, so we can compile and run this on x86_64 machines.

Get a CoreML model, e.g., `wget https://ml-assets.apple.com/coreml/models/Image/ImageClassification/MobileNetV2/MobileNetV2.mlmodel` or use [coremltools](https://github.com/apple/coremltools) to convert one. Then, we can convert the model by
```
./coreml2hwx MobileNetV2.mlmodel debug
```
And get results like

```
./coreml2hwx MobileNetV2.mlmodel debug
2021-05-24 18:47:38.549 coreml2hwx[44933:4104983] original mlmodel file: file:///Users/freedom/work/coreml_to_ane_hwx/MobileNetV2.mlmodel 
2021-05-24 18:47:39.175 coreml2hwx[44933:4104983] espresso model in mlmodelc directory: /var/folders/w5/979yc47d3xd7217w52w_59tm0000gn/T/MobileNetV2_BBAC2D27-E28E-4135-ABB4-E5B8C81C395B.mlmodelc/model.espresso.net 
2021-05-24 18:47:40.064 coreml2hwx[44933:4104983] options:
{
    InputNetworks =     (
                {
            NetworkPlistName = "net.plist";
            NetworkPlistPath = "/tmp/espresso_ir_dump/";
        }
    );
    OutputFileName = "model.hwx";
    OutputFilePath = "/tmp/hwx_output/MobileNetV2/";
}
2021-05-24 18:47:40.064 coreml2hwx[44933:4104983] result at /tmp/hwx_output/MobileNetV2/model.hwx
2021-05-24 18:47:40.064 coreml2hwx[44933:4104983] other debug information at /tmp/hwx_output/MobileNetV2/
```

## Documentation & Technical Guides

Comprehensive guides and architecture deep dives are available in the [`docs/`](docs/) directory:

- 📖 **[WORKFLOW_MLPACKAGE_TO_HWX_ANALYSIS.md](docs/WORKFLOW_MLPACKAGE_TO_HWX_ANALYSIS.md)**: End-to-end compilation pipeline walkthrough (PyTorch/TensorFlow $\rightarrow$ CoreML `.mlpackage` $\rightarrow$ `.mlmodelc` $\rightarrow$ MIL $\rightarrow$ `.hwx` generation and parsing).
- 📖 **[GUIDE_ANE_HWX_FORMAT.md](docs/GUIDE_ANE_HWX_FORMAT.md)**: Comprehensive architectural reference on the `.hwx` Mach-O container, task descriptor headers, and instruction stream formatting across generations (H13–H19).
- 📖 **[GUIDE_ANE_FEATURE_SUPPORT_BY_GENERATION.md](docs/GUIDE_ANE_FEATURE_SUPPORT_BY_GENERATION.md)**: Per-generation feature support matrix and compiler setter timeline across ANE ISA versions.
- 📖 **[GUIDE_ANE_FUTURE_ISA_V26_V36.md](docs/GUIDE_ANE_FUTURE_ISA_V26_V36.md)**: Forward-looking architecture and register-delta reference for the unreleased `ANECompiler` ISA versions (`v26`, `v28`, `v31`, `v36`) — reordered TD header, CCDMA, `UserSlot`, `ReswizzleConfig`, native `MX` formats, `2DWinogradMode`, `DP2AddMode`, and `TileDMASrc2` 4D strides.
- 📖 **[GUIDE_H18G_H19_BONDED_NETWORKS.md](docs/GUIDE_H18G_H19_BONDED_NETWORKS.md)**: Architectural analysis of the major shift in H18g/H19: dual-network bundling (`main__nonbonded` + `main__bonded`), cooperative multi-engine execution across ANE 0/1, 2D spatial DAG slicing, and the new `__RUNTIME` segment.
- 📖 **[GUIDE_ANE_WINOGRAD.md](docs/GUIDE_ANE_WINOGRAD.md)**: Decompiled validation logic for 1D/2D Winograd convolution — allowed kernel/stride shapes, the fp8/UINT8 weight-format exclusions, per-generation support history, and the compiler's cost-model decision logic for when Winograd is actually used.
- 📖 **[GUIDE_ANE_FP8_HALFWU_AND_STOCHASTIC_ROUNDING.md](docs/GUIDE_ANE_FP8_HALFWU_AND_STOCHASTIC_ROUNDING.md)**: Hardware encodings, compiler contracts, and decompiled validation rules for FP8 (`E4M3`), Half Work-Unit mode (`HalfWU`), and Stochastic Rounding (`NE.RoundModeCfg` + `SRSeed[0..3]`).
- 📖 **[ANE_RCAS_ARCHITECTURE_REPORT.md](docs/ANE_RCAS_ARCHITECTURE_REPORT.md)**: Reverse-engineering report on the Neural Engine RCAS (`OpMode=5`) compiler pipeline and `RcasConfig` bitfields.
- 📖 **[ANE_A19_PRO_OP_CATALOG.md](docs/ANE_A19_PRO_OP_CATALOG.md)**: CoreML MIL and MPSGraph direct-to-ANE op support catalog on A19 Pro (`h18p`).
- 📖 **[ANALYSIS_UAF_FM_GenerativeModels_binary_0.md](docs/ANALYSIS_UAF_FM_GenerativeModels_binary_0.md)**: Analysis of Apple's on-device Foundation Models `binary_0.hwx` compiled ANE graph.
- 📖 **[INVESTIGATION_PE_CONDITION_ENCODING.md](docs/INVESTIGATION_PE_CONDITION_ENCODING.md)**: Derivation and verification of Planar Engine `cond` encoding and follow-up resolution of `PE_Config.nl`.
- 📖 **[INVESTIGATION_TD_HEADER_EVENT_LOGGING.md](docs/INVESTIGATION_TD_HEADER_EVENT_LOGGING.md)**: Reverse-engineering of the task descriptor header event-logging masks and `aned` Mach-O patching path.
- 📖 **[HOWTO_VERIFY_H18G_ISA_AND_SUBTYPE.md](docs/HOWTO_VERIFY_H18G_ISA_AND_SUBTYPE.md)**: Step-by-step reverse-engineering guide explaining how to discover and verify `h18g`'s true CPU subtype and ISA version.
  > [!NOTE]
  > **Why a dedicated guide for H18g?**
  > In all previous generations, M-series variants shared the exact same CPU subtype and ISA version as their companion A-series base chip. For example, **H17g (M5)** and **H17 (A18 Pro)** both share **CPU Subtype 9 / ISA v19** (`ZinIrHalH17*`).
  >
  > However, **H18g (M6) breaks this convention**: despite its `h18*` naming prefix, it does *not* share Subtype 10 / ISA v20 with H18 (A19). Instead, `TargetH18g` instantiates `ZinIrHal2026BaseLine`, making it a **CPU Subtype 11 / ISA v24** architecture alongside H19 (A20 Pro). The guide details how this was proven via Mach-O header analysis, `ANECompiler` static disassembly, and dynamic LLDB tracing.

# mlmodelc to hwx
There are many compiled CoreML models in macOS and iOS. Some have meta infomation; some do not. For those
who do not have meta information, we still can dump information with ANECCompile/Zin compiler.

```
./mlmodelc2hwx /System/Library/PrivateFrameworks/CoreHandwriting.framework/Versions/A/Resources/zh.bundle debug
2021-06-14 15:00:23.145 mlmodelc2hwx[36034:2122508] espresso model in mlmodelc directory: /System/Library/PrivateFrameworks/CoreHandwriting.framework/Versions/A/Resources/zh.bundle/model.espresso.net 
2021-06-14 15:00:24.063 mlmodelc2hwx[36034:2122508] options:
{
    InputNetworks =     (
                {
            NetworkPlistName = "net.plist";
            NetworkPlistPath = "/tmp/espresso_ir_dump/";
        }
    );
    OutputFileName = "model.hwx";
    OutputFilePath = "/tmp/hwx_output/zh/";
}
2021-06-14 15:00:24.063 mlmodelc2hwx[36034:2122508] result at /tmp/hwx_output/zh/model.hwx
2021-06-14 15:00:24.063 mlmodelc2hwx[36034:2122508] other debug information at /tmp/hwx_output/zh/
```
In the DOT graph files in /tmp/hwx_output/zh/, we can see easily see the Chinese handwritten recongition CNN model takes a 48x48 bitmap and outputs a 29,321 array.  

# Credits
@geohot reverse-engineered lots ANE related information, including HWX format. See [ane code](https://github.com/tinygrad/tinygrad/tree/v0.10.3/extra/accel/ane) in tinygrad and his hacking videos.

@geekwish provided useful Espresso related information in his [ANETools](https://github.com/antgroup-arclab/ANETools).

---

## 🌐 Web-Based HWX Analyzer

Try the **interactive web-based parser** (no installation needed):

👉 **[https://freedomtan.github.io/coreml_to_ane_hwx/hwx_dump_js/](https://freedomtan.github.io/coreml_to_ane_hwx/hwx_dump_js/)**

Features:
- Drag & drop `.hwx` files directly in your browser
- Client-side parsing (no files uploaded to servers)
- Visual register inspector for all hardware blocks
- Supports H13-H19 architectures (A14-A20 Pro / M1-M6 chips)
- Generated by Antigravity CLI from the [ANE HWX Format Guide](docs/GUIDE_ANE_HWX_FORMAT.md)
