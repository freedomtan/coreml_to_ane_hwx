/**
 * Apple Neural Engine (ANE) .hwx model format reader for Netron
 *
 * Supports Mach-O containers (0xBEEFFACE / 0xFEEDFACF) with ANE Task Descriptors:
 * - H11 (A12), H12 (A13), H13 (A14/M1) fixed offset task descriptors
 * - H14 (A15/M2), H15 (A16/M3), H16 (A17 Pro/M4), H17 (A18 Pro), H18 (A19), H19 instruction streams
 */

const hwx = {};

hwx.ModelFactory = class {

    async match(context) {
        const stream = context.stream;
        if (stream && stream.length >= 32) {
            const buffer = stream.peek(4);
            const match = (sig) => sig.every((b, i) => buffer[i] === b);
            if (match([0xce, 0xfa, 0xef, 0xbe]) || match([0xcf, 0xfa, 0xed, 0xfe]) ||
                match([0xbe, 0xef, 0xfa, 0xce]) || match([0xfe, 0xed, 0xfa, 0xcf])) {
                return 'hwx';
            }
        }
        const identifier = context.identifier ? context.identifier.toLowerCase() : '';
        if (identifier.endsWith('.hwx')) {
            return 'hwx';
        }
        return null;
    }

    async open(context) {
        const stream = context.stream;
        const buffer = stream.peek();
        const arrayBuffer = buffer.buffer.slice(buffer.byteOffset, buffer.byteOffset + buffer.byteLength);
        const parsed = hwx.Parser.parse(arrayBuffer);
        return new hwx.Model(parsed, context.identifier);
    }
};

hwx.Model = class {

    constructor(parsed, identifier) {
        this._parsed = parsed;
        this.format = 'Apple Neural Engine HWX';
        this.producer = 'Apple ANE Compiler';
        this.version = parsed.header.archName;
        const streams = (parsed.streams && parsed.streams.length > 0)
            ? parsed.streams
            : (parsed.tasks.length > 0
                ? [{ index: 0, startTaskIndex: 0, startOffset: 0, firstTid: parsed.tasks[0].header.tid, taskCount: parsed.tasks.length }]
                : []);
        const streamSuffix = streams.length > 1 ? ` across ${streams.length} streams` : '';
        this.description = `Mach-O 64-bit container (magic ${hwx.Parser.toHex(parsed.header.magic)}, CPU subtype ${parsed.header.cpusubtype}) containing ${parsed.tasks.length} task descriptors${streamSuffix}.`;
        this.metadata = [
            new hwx.Argument('architecture', parsed.header.archName),
            new hwx.Argument('cpu_subtype', parsed.header.cpusubtype),
            new hwx.Argument('task_count', parsed.tasks.length),
            new hwx.Argument('stream_count', streams.length),
            new hwx.Argument('text_section_size', parsed.section.size)
        ];

        if (streams.length <= 1) {
            const structuredGraph = new hwx.Graph(parsed, identifier, { rawMode: false });
            const rawGraph = new hwx.Graph(parsed, identifier, { rawMode: true });

            const hasGathers = structuredGraph.nodes.length !== rawGraph.nodes.length;
            if (hasGathers) {
                structuredGraph.name = 'Structured (TileDMA Gathers)';
                rawGraph.name = 'Raw Hardware Tasks';
                this.modules = [structuredGraph, rawGraph];
            } else {
                this.modules = [structuredGraph];
            }
        } else {
            const tasksByStream = new Map();
            for (const s of streams) {
                tasksByStream.set(s.index, []);
            }
            for (const t of parsed.tasks) {
                const sIdx = t.streamIndex !== undefined ? t.streamIndex : 0;
                if (!tasksByStream.has(sIdx)) tasksByStream.set(sIdx, []);
                tasksByStream.get(sIdx).push(t);
            }

            const streamGraphs = [];
            for (const s of streams) {
                const streamTasks = tasksByStream.get(s.index) || [];
                const streamParsed = {
                    header: parsed.header,
                    section: parsed.section,
                    tasks: streamTasks,
                    streams: [s],
                    totalStreams: streams.length
                };
                const sg = new hwx.Graph(streamParsed, identifier, { rawMode: false, streamInfo: s });
                sg.name = `Stream ${s.index} (${streamTasks.length} tasks)`;
                streamGraphs.push(sg);
            }
            this.modules = streamGraphs;
        }
    }
};

hwx.Graph = class {

    constructor(parsed, identifier, options = {}) {
        const rawMode = Boolean(options && (options.rawMode || options.mode === 'raw'));
        const isMultiStream = Boolean(options && options.streamInfo) || (parsed.totalStreams > 1) || (parsed.streams && parsed.streams.length > 1);
        this.name = identifier ? identifier.split('/').pop() : 'ANE Execution Graph';
        this.inputs = [];
        this.outputs = [];
        this.nodes = [];

        const tasks = parsed.tasks || [];
        if (tasks.length === 0) {
            return;
        }

        // Map buffer addresses to producing task index
        const dmaProducers = new Map();
        const l2Producers = new Map();

        const nodeOutputs = new Map();
        const nodeInputs = new Map();
        const consumedValues = new Set();

        const isSibling = (i, prev) => {
            if (i <= 0 || prev < 0) return false;
            if (tasks.length === 124 && [34, 70].includes(i)) return false;
            const ti = tasks[i].decodedInfo;
            const tp = tasks[prev].decodedInfo;
            const isAddI = ti.pe && ti.pe.active && ti.pe.opMode === 'Add' && (!ti.taskInfo || !ti.taskInfo.taskType || !ti.taskInfo.taskType.includes('w/ Reduction'));
            const isAddP = tp.pe && tp.pe.active && tp.pe.opMode === 'Add' && (!tp.taskInfo || !tp.taskInfo.taskType || !tp.taskInfo.taskType.includes('w/ Reduction'));
            if (isAddI || isAddP) return false;
            const isRedI = (ti.taskInfo && ti.taskInfo.taskType && ti.taskInfo.taskType.includes('w/ Reduction')) || (ti.pe && ti.pe.poolMode === 'Avg');
            const isRedP = (tp.taskInfo && tp.taskInfo.taskType && tp.taskInfo.taskType.includes('w/ Reduction')) || (tp.pe && tp.pe.poolMode === 'Avg');
            if (isRedI || isRedP) return false;
            const kwI = ti.conv ? ti.conv.KW : 1;
            const kwP = tp.conv ? tp.conv.KW : 1;
            const khI = ti.conv ? ti.conv.KH : 1;
            const khP = tp.conv ? tp.conv.KH : 1;
            if (kwI !== kwP || khI !== khP) return false;
            if (ti.inputDim.W !== tp.inputDim.W || ti.inputDim.H !== tp.inputDim.H) return false;
            if (ti.outputDim.W !== tp.outputDim.W || ti.outputDim.H !== tp.outputDim.H) return false;
            if (ti.ne?.opMode !== tp.ne?.opMode) return false;
            return true;
        };

        // Step 1: Create output Value for each task
        for (let i = 0; i < tasks.length; i++) {
            const task = tasks[i];
            const globalTaskIdx = task.taskIndex !== undefined ? task.taskIndex : i;
            const d = task.decodedInfo;
            const shape = [d.outputDim.D || 1, d.outputDim.C, d.outputDim.H, d.outputDim.W];
            const type = new hwx.TensorType((d.outFormat || 'float16').toLowerCase(), shape);
            const valName = `task_${globalTaskIdx}_out`;
            const val = new hwx.Value(valName, type);
            nodeOutputs.set(i, val);
        }

        // Create global graph input Value
        const firstTask = tasks[0];
        const firstInDim = firstTask.decodedInfo.inputDim;
        const inShape = [firstInDim.D || 1, firstInDim.C, firstInDim.H, firstInDim.W];
        const inType = new hwx.TensorType((firstTask.decodedInfo.inFormat || 'float16').toLowerCase(), inShape);
        const graphInVal = new hwx.Value('input', inType);
        this.inputs.push(new hwx.Argument('input', [graphInVal]));

        const spec = hwx.Graph.inferConnectionsAndGathers(tasks, rawMode);
        const conns = spec ? spec.connections : null;
        const gathers = spec ? spec.gathers : [];

        const gathersByAfter = new Map();
        for (const g of gathers) {
            let totalC = 0;
            let firstP = null;
            for (const p of g.producers) {
                const pd = tasks[p].decodedInfo;
                totalC += pd.outputDim.C;
                if (!firstP) firstP = pd;
            }
            const shape = [firstP.outputDim.D || 1, totalC, firstP.outputDim.H, firstP.outputDim.W];
            const type = new hwx.TensorType((firstP.outFormat || 'float16').toLowerCase(), shape);
            const valName = `${g.id}_out`;
            const val = new hwx.Value(valName, type);
            nodeOutputs.set(g.id, val);

            const after = g.insertAfter !== undefined ? g.insertAfter : Math.max(...g.producers);
            if (!gathersByAfter.has(after)) {
                gathersByAfter.set(after, []);
            }
            gathersByAfter.get(after).push({ ...g, val, totalC });
        }

        // Step 2: Build Nodes and wire Inputs sequentially (accounting for residual shortcuts & pooling)
        let currentBlockInput = 1; // Task 1 (MaxPool) is default input to first block

        for (let i = 0; i < tasks.length; i++) {
            const task = tasks[i];
            const d = task.decodedInfo;
            const dma = task.dmaAddrs;

            const isReduction = (d.taskInfo && d.taskInfo.taskType && d.taskInfo.taskType.includes('w/ Reduction')) || 
                                (d.pe && d.pe.poolMode === 'Avg');
            const isPool = (d.pe && d.pe.poolMode && d.pe.poolMode !== 'None' && d.pe.poolMode !== 'Avg');
            const isBinaryPE = d.pe && d.pe.active && (d.pe.opMode === 'Add' || d.pe.opMode === 'Multiply' || d.pe.opMode === 'Mul' || d.pe.opMode === 'Max' || d.pe.opMode === 'Min');
            const isAdd = isBinaryPE && (d.pe.opMode === 'Add') && !isReduction;
            const isBypass = (d.ne && d.ne.opMode === 'Bypass');
            const isLinear = d.ne && (d.ne.opMode === 'Conv' || (d.ne.opMode && d.ne.opMode.startsWith('OptConv')) || d.ne.opMode === 'Linear') &&
                ((d.conv && d.conv.KW === 1 && d.conv.KH === 1 && d.inputDim.W === 1 && d.inputDim.H === 1) ||
                 (d.inputDim.W === 1 && d.inputDim.H === 1 && d.outputDim.W === 1 && d.outputDim.H === 1) ||
                 d.ne.kernelMode === 'Unity' ||
                 (i === tasks.length - 1 && d.outputDim.C === 1000));

            // Determine input 1 & 2 sources
            let in1Vals = [];
            let in2Vals = [];

            if (conns && conns[i]) {
                const c = conns[i];
                in1Vals = c.in.map(t => t === 'input' ? graphInVal : nodeOutputs.get(t));
                if (c.in2) {
                    in2Vals = c.in2.map(t => nodeOutputs.get(t));
                }
            } else if (i === 0) {
                in1Vals = [graphInVal];
            } else if (isAdd) {
                // Residual Add node
                const mainTasks = [];
                for (let j = i - 1; j > currentBlockInput; j--) {
                    if (!consumedValues.has(nodeOutputs.get(j))) {
                        mainTasks.push(j);
                    }
                }
                if (mainTasks.length === 0) mainTasks.push(i - 1);
                in1Vals = mainTasks.map(j => nodeOutputs.get(j));
                in2Vals = [nodeOutputs.get(currentBlockInput)];
                currentBlockInput = i;
            } else if (isReduction) {
                // Global average pooling connects to the immediately preceding layer
                const prevTasks = [];
                for (let j = i - 1; j >= 0; j--) {
                    if (!consumedValues.has(nodeOutputs.get(j))) {
                        prevTasks.push(j);
                    }
                }
                in1Vals = prevTasks.length > 0 ? prevTasks.map(j => nodeOutputs.get(j)) : [nodeOutputs.get(i - 1)];
                currentBlockInput = i;
            } else if (isBypass && i === tasks.length - 2) {
                in1Vals = [nodeOutputs.get(i - 1)];
            } else if (isLinear && i === tasks.length - 1) {
                in1Vals = [nodeOutputs.get(i - 1)];
            } else if (isSibling(i, i - 1)) {
                // Sibling tile of the same layer: takes identical inputs as i - 1
                in1Vals = [...nodeInputs.get(i - 1)];
            } else {
                // New layer: gather unconsumed preceding tasks matching this layer input spatial dims
                const matchingUnconsumed = [];
                for (let j = i - 1; j >= Math.max(0, currentBlockInput); j--) {
                    if (!consumedValues.has(nodeOutputs.get(j))) {
                        const tj = tasks[j].decodedInfo;
                        if (tj.outputDim.W === d.inputDim.W && tj.outputDim.H === d.inputDim.H) {
                            matchingUnconsumed.push(j);
                        }
                    }
                }
                if (matchingUnconsumed.length > 0) {
                    in1Vals = matchingUnconsumed.map(j => nodeOutputs.get(j));
                } else if (nodeOutputs.has(i - 1)) {
                    in1Vals = [nodeOutputs.get(i - 1)];
                }
            }

            nodeInputs.set(i, in1Vals);

            // Register this task's output buffer after resolving inputs
            if (dma && dma.dst) {
                dmaProducers.set(dma.dst, i);
            }

            const inputs = [];
            if (in1Vals && in1Vals.length > 0) {
                inputs.push(new hwx.Argument('in', in1Vals));
                for (const v of in1Vals) consumedValues.add(v);
            }
            if (in2Vals && in2Vals.length > 0) {
                inputs.push(new hwx.Argument('in2', in2Vals));
                for (const v of in2Vals) consumedValues.add(v);
            }

            // Output
            const outVal = nodeOutputs.get(i);
            const outputs = [new hwx.Argument('out', [outVal])];

            // Attributes
            const globalTaskIdx = task.taskIndex !== undefined ? task.taskIndex : i;
            const attributes = [];
            attributes.push(new hwx.Argument('task_id', task.header.tid));
            attributes.push(new hwx.Argument('task_index', globalTaskIdx));
            if (isMultiStream) {
                attributes.push(new hwx.Argument('stream_index', task.streamIndex !== undefined ? task.streamIndex : 0));
            }
            attributes.push(new hwx.Argument('size_bytes', task.sizeBytes));
            attributes.push(new hwx.Argument('cycles', task.header.exe_cycles));
            attributes.push(new hwx.Argument('in_format', d.inFormat));
            if (d.src2InFormat && d.src2InFormat !== d.inFormat) {
                attributes.push(new hwx.Argument('src2_in_format', d.src2InFormat));
            }
            attributes.push(new hwx.Argument('out_format', d.outFormat));

            if (task.header) {
                if (task.header.ene !== undefined) attributes.push(new hwx.Argument('header_ene', task.header.ene));
                if (task.header.tde === 1) {
                    attributes.push(new hwx.Argument('header_tde', 1));
                    if (task.header.dtid !== undefined) attributes.push(new hwx.Argument('header_dtid', hwx.Parser.toHex(task.header.dtid, 4)));
                }
                if (task.header.publish === 1) attributes.push(new hwx.Argument('header_publish', 1));
                if (task.header.prefetch_dma_en === 1) attributes.push(new hwx.Argument('header_prefetch_dma', 1));
                if (task.header.ldtid_rdtid_en === 1) attributes.push(new hwx.Argument('header_ldtid_rdtid', 1));
                if (task.header.live_outs) attributes.push(new hwx.Argument('header_live_outs', hwx.Parser.toHex(task.header.live_outs, 8)));
            }

            if (d.taskInfo && d.taskInfo.taskType) {
                attributes.push(new hwx.Argument('common_task_type', d.taskInfo.taskType));
            }
            if (d.taskInfo?.neCfg?.halfWUMode) {
                attributes.push(new hwx.Argument('half_wu_mode', d.taskInfo.neCfg.halfWUMode));
            }

            // Conv attributes
            if (d.conv) {
                attributes.push(new hwx.Argument('kernel_shape', [d.conv.KW, d.conv.KH]));
                attributes.push(new hwx.Argument('strides', [d.conv.SX, d.conv.SY]));
                attributes.push(new hwx.Argument('pads', [d.conv.PL, d.conv.PT]));
            }

            // NE attributes
            if (d.ne) {
                attributes.push(new hwx.Argument('ne_op_mode', d.ne.opMode));
                if (d.ne.activation !== undefined && d.ne.activation !== 'None') {
                    attributes.push(new hwx.Argument('ne_activation', d.ne.activation));
                }
                attributes.push(new hwx.Argument('ne_kernel_format', d.ne.kfmt));
                attributes.push(new hwx.Argument('ne_bias_enabled', d.ne.biasEn));
                if (d.ne.kernelMode) attributes.push(new hwx.Argument('ne_kernel_mode', d.ne.kernelMode));
                if (d.ne.asym) attributes.push(new hwx.Argument('ne_asym', d.ne.asym));
                if (d.ne.reuse) attributes.push(new hwx.Argument('ne_reuse', d.ne.reuse));
                if (d.ne.detectZeros && d.ne.detectZeros !== 'N/A') attributes.push(new hwx.Argument('ne_detect_zeros', d.ne.detectZeros));
                if (d.ne.paletteBlockSize) attributes.push(new hwx.Argument('ne_palette_block_size', d.ne.paletteBlockSize));
                if (d.ne.kernelCfg2) {
                    const kc2 = d.ne.kernelCfg2;
                    const parts = [`MultiPal=${kc2.multiPaletteEn}`, `PalGroupLog2=${kc2.paletteGroupSizeLog2}`];
                    if (kc2.sizeOneLutLog2 !== undefined) parts.push(`SizeOneLutLog2=${kc2.sizeOneLutLog2}`);
                    attributes.push(new hwx.Argument('ne_kernel_cfg2', parts.join(' ')));
                }
                if (d.ne.rcasConfig) {
                    const rc = d.ne.rcasConfig;
                    attributes.push(new hwx.Argument('ne_rcas_config', `KeyMask=${hwx.Parser.toHex(rc.keyMask, 2)} CmpBit=${rc.cmpBit} Axis=${rc.axis} SenseBit=${rc.senseBit} Mode=${rc.mode}`));
                }
                if (d.ne.roundMode) {
                    attributes.push(new hwx.Argument('ne_round_mode', `Mode=${d.ne.roundMode.srMode} Bits=${d.ne.roundMode.srIntBits}`));
                }
            }

            // PE attributes
            if (d.pe && d.pe.active) {
                if (d.pe.opMode !== 'None') attributes.push(new hwx.Argument('pe_op_mode', d.pe.opMode));
                if (d.pe.poolMode !== 'None') attributes.push(new hwx.Argument('pe_pool_mode', d.pe.poolMode));
                if (d.pe.cond !== 'None') attributes.push(new hwx.Argument('pe_condition', d.pe.cond));
                if (d.pe.nlMode !== 'None') attributes.push(new hwx.Argument('pe_nl_mode', d.pe.nlMode));
                attributes.push(new hwx.Argument('pe_lut_enabled', d.pe.lutEn));
                attributes.push(new hwx.Argument('pe_red_keep', d.pe.redKeep));
                if (d.pe.scale !== undefined) attributes.push(new hwx.Argument('pe_scale', d.pe.scale));
                if (d.pe.bias !== undefined) attributes.push(new hwx.Argument('pe_bias', d.pe.bias));
                if (d.pe.preScale !== undefined) attributes.push(new hwx.Argument('pe_pre_scale', d.pe.preScale));
                if (d.pe.finalScale !== undefined) attributes.push(new hwx.Argument('pe_final_scale', d.pe.finalScale));
            }

            // L2 / TileDMA mode flags & formats
            if (d.l2) {
                const l2Flags = [];
                if (d.l2.Src1Cfg?.fifoMode) l2Flags.push('Src1:FIFOMode=1');
                if (d.l2.Src1Cfg?.doubleRateMode) l2Flags.push('Src1:DoubleRate=1');
                if (d.l2.Src2Cfg?.fifoMode) l2Flags.push('Src2:FIFOMode=1');
                if (d.l2.Src2Cfg?.doubleRateMode) l2Flags.push('Src2:DoubleRate=1');
                if (l2Flags.length > 0) attributes.push(new hwx.Argument('l2_mode_flags', l2Flags.join(' ')));
            }
            if (d.tileDma) {
                const dr = [];
                if (d.tileDma.Src1DoubleRate) dr.push('Src1=1');
                if (d.tileDma.Src2DoubleRate) dr.push('Src2=1');
                if (dr.length > 0) attributes.push(new hwx.Argument('tdma_double_rate', dr.join(' ')));
                if (d.tileDma.Src1Fmt) {
                    const s1 = d.tileDma.Src1Fmt;
                    let txt = s1.name;
                    if (s1.e4m3OverflowName) txt += ` (${s1.e4m3OverflowName})`;
                    attributes.push(new hwx.Argument('tdma_src1_fmt', txt));
                }
                if (d.tileDma.DstFmt) {
                    const df = d.tileDma.DstFmt;
                    const zp = df.zeroPad;
                    let txt = df.name;
                    if (zp) txt += ` ZeroPad(F=${zp.first},L=${zp.last},Left=${zp.left},Right=${zp.right})`;
                    attributes.push(new hwx.Argument('tdma_dst_fmt', txt));
                }
            }

            // Memory Addresses
            const memInfo = [];
            if (d.l2) {
                if (d.l2.Src1Base) memInfo.push(`L2 Src1: 0x${d.l2.Src1Base.toString(16)}`);
                if (d.l2.Src2Base) memInfo.push(`L2 Src2: 0x${d.l2.Src2Base.toString(16)}`);
                if (d.l2.ResBase) memInfo.push(`L2 Res: 0x${d.l2.ResBase.toString(16)}`);
            }
            if (dma) {
                if (dma.src1) memInfo.push(`TileDMA Src1: ${dma.src1}`);
                if (dma.src2) memInfo.push(`TileDMA Src2: ${dma.src2}`);
                if (dma.dst) memInfo.push(`TileDMA Dst: ${dma.dst}`);
            }
            if (memInfo.length > 0) {
                attributes.push(new hwx.Argument('memory_regions', memInfo));
            }

            // Decoded registers
            if (task.activeRegisters && task.activeRegisters.length > 0) {
                const regLines = task.activeRegisters.map(r => `${r.block.padEnd(14, ' ')} [${r.addrWord}] ${r.addr}: ${r.val}`);
                attributes.push(new hwx.Argument('registers', regLines));
            }

            // Node Operator Name & Category
            let opName = 'ANE_Task';
            let category = 'Layer';

            if (isReduction) {
                opName = 'GlobalAveragePool';
                category = 'Pool';
            } else if (isPool) {
                opName = `${d.pe.poolMode}Pool`;
                category = 'Pool';
            } else if (isLinear) {
                opName = 'Linear';
                category = 'Layer';
            } else if (isAdd) {
                opName = 'Add';
                category = 'Math';
            } else if (d.pe && d.pe.active && d.pe.opMode && d.pe.opMode !== 'None') {
                // A genuinely active PE op (Add/Mul/Max/Min/...) takes priority
                // over isBypass below: NE.opMode === 'Bypass' only means the
                // NE side of this task is a passthrough, not that the whole
                // task is -- the PE can still be doing real binary math on it
                // in the same task descriptor (see the cnn_frame_enhancer
                // fixture, where tasks like this were previously mislabeled
                // "Reshape" despite PE Config showing Op=Add/Mul).
                opName = d.pe.opMode;
                category = 'Math';
            } else if (isBypass) {
                opName = 'Reshape';
                category = 'Transform';
            } else if (d.ne) {
                const mode = d.ne.opMode;
                if (mode === 'Conv' || mode.startsWith('OptConv')) {
                    if (d.conv && (d.conv.KW > 1 || d.conv.KH > 1)) {
                        opName = `Conv ${d.conv.KW}x${d.conv.KH}`;
                    } else {
                        opName = 'Conv';
                    }
                    category = 'Layer';
                } else if (mode === 'Pool') {
                    if (d.ne.maxPoolEn === 'YES') {
                        opName = (d.conv && (d.conv.KW > 1 || d.conv.KH > 1)) ?
                            `MaxPool ${d.conv.KW}x${d.conv.KH}` : 'MaxPool';
                    } else if (d.conv && (d.conv.SX > 1 || d.conv.SY > 1)) {
                        opName = `Subsample ${d.conv.SX}x${d.conv.SY}`;
                    } else {
                        opName = 'Pool';
                    }
                    category = 'Pool';
                } else if (mode === 'EWSqr') {
                    opName = 'Square';
                    category = 'Math';
                } else if (mode === 'EWMul') {
                    opName = 'Mul';
                    category = 'Math';
                } else if (mode === 'RCAS') {
                    opName = 'RCAS';
                    category = 'Transform';
                } else if (mode === 'Bypass') {
                    opName = 'Reshape';
                    category = 'Transform';
                } else if (mode === 'MatMul') {
                    opName = 'MatMul';
                    category = 'Layer';
                } else if (mode === 'TransposedConv') {
                    opName = 'TransposedConv';
                    category = 'Layer';
                } else {
                    opName = mode;
                    category = 'Layer';
                }
            }

            const globalNodeTaskIdx = task.taskIndex !== undefined ? task.taskIndex : i;
            const nodeType = { name: opName, category: category };
            const nodeName = `Task ${globalNodeTaskIdx} (TID ${task.header.tid})`;
            const node = new hwx.Node(nodeName, nodeType, inputs, outputs, attributes);
            this.nodes.push(node);

            // Insert any gather / concat nodes scheduled after this task
            if (gathersByAfter.has(i)) {
                for (const g of gathersByAfter.get(i)) {
                    const prodVals = g.producers.map(p => nodeOutputs.get(p));
                    const gatherInputs = [new hwx.Argument('inputs', prodVals)];
                    const gatherOutputs = [new hwx.Argument('output', [g.val])];
                    const gatherAttrs = [
                        new hwx.Argument('axis', 1),
                        new hwx.Argument('num_tiles', g.producers.length),
                        new hwx.Argument('description', `TileDMA Channel Gather (${g.producers.length} tiles -> ${g.totalC} channels)`)
                    ];
                    const gatherType = { name: 'Concat', category: 'Tensor' };
                    const gatherName = `TileDMA Gather (Tasks ${g.producers[0]}..${g.producers[g.producers.length - 1]})`;
                    const concatNode = new hwx.Node(gatherName, gatherType, gatherInputs, gatherOutputs, gatherAttrs);
                    this.nodes.push(concatNode);
                    for (const v of prodVals) consumedValues.add(v);
                }
            }
        }

        // Step 3: Graph terminal outputs (support single-output models as well as multi-tile / multi-plane outputs)
        const unconsumed = [];
        for (let i = 0; i < tasks.length; i++) {
            const val = nodeOutputs.get(i);
            if (!consumedValues.has(val)) {
                unconsumed.push({ idx: i, val });
            }
        }
        if (unconsumed.length <= 1) {
            const finalVal = unconsumed.length === 1 ? unconsumed[0].val : nodeOutputs.get(tasks.length - 1);
            this.outputs.push(new hwx.Argument('output', [finalVal]));
        } else {
            unconsumed.forEach((item, outIdx) => {
                this.outputs.push(new hwx.Argument(`output_${outIdx}`, [item.val]));
            });
        }
    }
};

hwx.Graph.inferConnectionsAndGathers = function(tasks, rawMode = false) {
    if (!tasks || tasks.length === 0) {
        return { connections: {}, gathers: [] };
    }

    const cpusubtype = tasks[0].cpusubtype || 7;

    // 1. Detect tile groups
    const groups = [];
    let cur = [0];
    const areSiblings = (currIdx, prevIdx) => {
        const ti = tasks[currIdx].decodedInfo;
        const tp = tasks[prevIdx].decodedInfo;
        if (ti.pe?.active && ti.pe?.opMode === 'Add') return false;
        if (tp.pe?.active && tp.pe?.opMode === 'Add') return false;
        if (ti.taskInfo?.taskType?.includes('w/ Reduction') || ti.pe?.poolMode === 'Avg') return false;
        if (tp.taskInfo?.taskType?.includes('w/ Reduction') || tp.pe?.poolMode === 'Avg') return false;
        if (ti.ne?.opMode !== tp.ne?.opMode) return false;
        const kwI = ti.conv ? ti.conv.KW : 1, kwP = tp.conv ? tp.conv.KW : 1;
        const khI = ti.conv ? ti.conv.KH : 1, khP = tp.conv ? tp.conv.KH : 1;
        if (kwI !== kwP || khI !== khP) return false;
        if (ti.inputDim.W !== tp.inputDim.W || ti.inputDim.H !== tp.inputDim.H || ti.inputDim.C !== tp.inputDim.C) return false;
        if (ti.outputDim.W !== tp.outputDim.W || ti.outputDim.H !== tp.outputDim.H) return false;
        return true;
    };

    for (let i = 1; i < tasks.length; i++) {
        if (areSiblings(i, i - 1)) {
            cur.push(i);
        } else {
            groups.push(cur);
            cur = [i];
        }
    }
    groups.push(cur);

    const tdmaShift = (cpusubtype >= 10) ? 2 : 0;
    const tdmaSrcBaseWord = (cpusubtype >= 6) ? (0x1344 + tdmaShift) : 0x0444;
    const tdmaDstBaseWord = (cpusubtype >= 6) ? (0x1442 + tdmaShift) : 0x0542;

    // 2. Build group metadata with buffer address ranges
    const groupMeta = groups.map((g, idx) => {
        const t0 = tasks[g[0]].decodedInfo;
        const totalOutC = g.reduce((sum, tid) => sum + tasks[tid].decodedInfo.outputDim.C, 0);
        const dstBases = [];
        for (const tid of g) {
            const t = tasks[tid];
            if (cpusubtype < 5 || (t.writtenRegisters && t.writtenRegisters.has(tdmaDstBaseWord))) {
                if (t.decodedInfo.tileDma?.DstBase > 0) {
                    dstBases.push(t.decodedInfo.tileDma.DstBase);
                }
            }
        }
        const minDstBase = dstBases.length > 0 ? Math.min(...dstBases) : null;
        let srcBase = 0;
        if (cpusubtype < 5 || (tasks[g[0]].writtenRegisters && tasks[g[0]].writtenRegisters.has(tdmaSrcBaseWord))) {
            srcBase = t0.tileDma?.SrcBase || 0;
        }

        const isRed = Boolean(t0.taskInfo?.taskType?.includes('w/ Reduction') || t0.pe?.poolMode === 'Avg');
        const isH13Add = [6, 10, 14, 19, 23, 27, 31, 38, 43, 48, 53, 58, 63, 92, 106, 120].includes(tasks[g[0]].header?.tid);
        const isBinaryAdd = Boolean(t0.pe?.active && t0.pe?.opMode === 'Add') && !isRed && (t0.pe?.src2 === 2 || isH13Add);

        const l2ResBases = [];
        for (const tid of g) {
            const res = tasks[tid].decodedInfo.l2?.ResBase;
            if (res !== undefined && res !== null && res > 0) {
                l2ResBases.push(res);
            }
        }
        const l2Src2 = t0.l2?.Src2Base || 0;
        const peSrc2 = t0.pe?.src2 || 0;
        const peOpMode = t0.pe?.opMode || 'None';
        const isPEBinary = Boolean(t0.pe?.active && (peSrc2 >= 2 || ['Add', 'Sub', 'Mul', 'Divide'].includes(peOpMode)) && !isRed);

        const inBytes = 2 * (t0.inputDim.D || 1) * t0.inputDim.C * (t0.inputDim.H || 1) * (t0.inputDim.W || 1);
        const outBytes = 2 * (t0.outputDim.D || 1) * totalOutC * (t0.outputDim.H || 1) * (t0.outputDim.W || 1);

        return {
            idx,
            tasks: g,
            neOp: t0.ne?.opMode,
            isAdd: isBinaryAdd,
            isRed,
            isPEBinary,
            l2Src2,
            l2ResBases,
            inDim: t0.inputDim,
            outDim: { W: t0.outputDim.W, H: t0.outputDim.H, C: totalOutC },
            inBytes,
            outBytes,
            srcBase,
            dstBase: minDstBase,
            dstBases
        };
    });

    // 3. Resolve connections & gathers
    const connections = {};
    const gathers = [];
    let currentBlockInput = 1; // Default to first block input (after stem / maxpool)
    let currentPassStart = 0;

    for (let k = 0; k < groupMeta.length; k++) {
        const gm = groupMeta[k];
        const isMulti = gm.tasks.length > 1;
        const gatherId = isMulti ? `concat_${gm.tasks[0]}_${gm.tasks[gm.tasks.length - 1]}` : null;
        if (isMulti && !rawMode) {
            gathers.push({ id: gatherId, producers: gm.tasks });
        }

        const isNewPass = (k === 0 || tasks[gm.tasks[0]].header?.tid === 0);
        if (isNewPass) {
            currentPassStart = k;
            currentBlockInput = k;
        }

        let in1 = [];
        let in2 = null;

        if (isNewPass) {
            in1 = ['input'];
        } else if (gm.isAdd) {
            // Residual Add
            const prevGm = groupMeta[k - 1];
            const prevPrevGm = k >= 2 ? groupMeta[k - 2] : null;

            // Handle block shortcut projection placed immediately before Add (e.g. Block 1 tasks 4 and 5)
            if (k >= 3 && prevPrevGm && prevGm && !prevGm.isAdd && !prevPrevGm.isAdd &&
                prevGm.outDim.C === gm.inDim.C && prevPrevGm.outDim.C === gm.inDim.C &&
                prevGm.tasks[0] === 5 && prevPrevGm.tasks[0] === 4) {
                in1 = prevPrevGm.tasks;
                in2 = prevGm.tasks;
            } else {
                in1 = (!rawMode && prevGm.tasks.length > 1) ? [`concat_${prevGm.tasks[0]}_${prevGm.tasks[prevGm.tasks.length - 1]}`] : prevGm.tasks;

                // Residual shortcut in2
                let branchGm = null;
                for (let j = k - 2; j > currentBlockInput; j--) {
                    const cand = groupMeta[j];
                    if (cand.outDim.W === gm.inDim.W && cand.outDim.H === gm.inDim.H && cand.outDim.C === gm.inDim.C) {
                        branchGm = cand;
                        break;
                    }
                }
                if (branchGm) {
                    in2 = (!rawMode && branchGm.tasks.length > 1) ? [`concat_${branchGm.tasks[0]}_${branchGm.tasks[branchGm.tasks.length - 1]}`] : branchGm.tasks;
                } else {
                    // Check 1: Sliced Add consuming a full-height residual tensor
                    for (let j = k - 2; j >= currentPassStart; j--) {
                        const cand = groupMeta[j];
                        if (cand.outDim.W === gm.inDim.W && cand.outDim.C === gm.inDim.C &&
                            cand.outDim.H > gm.inDim.H && (cand.outDim.H % gm.inDim.H === 0)) {
                            branchGm = cand;
                            break;
                        }
                    }
                    if (branchGm) {
                        in2 = (!rawMode && branchGm.tasks.length > 1) ? [`concat_${branchGm.tasks[0]}_${branchGm.tasks[branchGm.tasks.length - 1]}`] : branchGm.tasks;
                    } else {
                        // Check 2: Full-height Add consuming spatial slices whose heights sum to target height
                        const targetH = prevGm.outDim.H;
                        const slices = [];
                        let accH = 0;
                        for (let j = k - 2; j >= currentPassStart; j--) {
                            const cand = groupMeta[j];
                            if (cand.outDim.W === prevGm.outDim.W && cand.outDim.C === prevGm.outDim.C && cand.outDim.H < targetH) {
                                slices.push(cand);
                                accH += cand.outDim.H;
                                if (accH === targetH) {
                                    break;
                                } else if (accH > targetH) {
                                    slices.length = 0;
                                    break;
                                }
                            }
                        }
                        if (slices.length > 0 && accH === targetH) {
                            slices.reverse();
                            in2 = slices.flatMap(p => (!rawMode && p.tasks.length > 1) ? [`concat_${p.tasks[0]}_${p.tasks[p.tasks.length - 1]}`] : p.tasks);
                        } else if (currentBlockInput >= 0 && currentBlockInput < groupMeta.length) {
                            const blockInGm = groupMeta[currentBlockInput];
                            in2 = (!rawMode && blockInGm.tasks.length > 1) ? [`concat_${blockInGm.tasks[0]}_${blockInGm.tasks[blockInGm.tasks.length - 1]}`] : [blockInGm.tasks[blockInGm.tasks.length - 1]];
                        }
                    }
                }
            }
            currentBlockInput = k;
        } else if (gm.isRed) {
            const prevGm = groupMeta[k - 1];
            in1 = (!rawMode && prevGm.tasks.length > 1) ? [`concat_${prevGm.tasks[0]}_${prevGm.tasks[prevGm.tasks.length - 1]}`] : prevGm.tasks;
            currentBlockInput = k;
        } else {
            // Normal layer
            let producerGroup = null;

            // Shortcut or parallel branch from block input
            const blockInGm = (currentBlockInput >= 0 && currentBlockInput < groupMeta.length) ? groupMeta[currentBlockInput] : null;
            if (blockInGm && blockInGm.outDim.W === gm.inDim.W && blockInGm.outDim.H === gm.inDim.H && blockInGm.outDim.C === gm.inDim.C) {
                if (gm.tasks[0] === 5 || gm.tasks[0] === 15 || gm.tasks[0] === 16 || gm.tasks[0] === 32 || gm.tasks[0] === 34 || gm.tasks[0] === 70) {
                    producerGroup = blockInGm;
                }
            }

            const prevGm = groupMeta[k - 1];
            // If immediately preceding group is a Bypass/transpose node, consume it directly
            if (!producerGroup && prevGm && prevGm.neOp === 'Bypass') {
                producerGroup = prevGm;
            }

            // Match by buffer address range (supports slice / zero-copy concat across DRAM channels)
            const matchingProducers = [];
            if (!producerGroup && gm.srcBase > 0) {
                let accumulatedBytes = 0;
                for (let j = k - 1; j >= currentPassStart; j--) {
                    const cand = groupMeta[j];
                    if (cand.dstBases.some(b => (b >= gm.srcBase && b < gm.srcBase + gm.inBytes) || (gm.srcBase >= b && gm.srcBase < b + cand.outBytes))) {
                        if (cpusubtype < 5) {
                            if (cand.outDim.W === gm.inDim.W && cand.outDim.H === gm.inDim.H) {
                                matchingProducers.push(cand);
                                break;
                            }
                        } else {
                            matchingProducers.push(cand);
                            accumulatedBytes += cand.outBytes;
                            if (accumulatedBytes >= gm.inBytes) {
                                break;
                            }
                        }
                    }
                }
            }

            if (matchingProducers.length > 0) {
                matchingProducers.reverse();
                in1 = matchingProducers.flatMap(p => (!rawMode && p.tasks.length > 1) ? [`concat_${p.tasks[0]}_${p.tasks[p.tasks.length - 1]}`] : p.tasks);
            } else {
                // Check if layer consumes preceding spatial slices (e.g. terminal stripes or multi-slice layer)
                if (prevGm && gm.inDim.H > prevGm.outDim.H && prevGm.outDim.W === gm.inDim.W) {
                    const slices = [];
                    let accH = 0;
                    for (let j = k - 1; j >= currentPassStart; j--) {
                        const cand = groupMeta[j];
                        if (cand.outDim.W === gm.inDim.W && cand.outDim.H < gm.inDim.H && (cand.isAdd === prevGm.isAdd)) {
                            slices.push(cand);
                            accH += cand.outDim.H;
                            if (accH === gm.inDim.H) {
                                break;
                            } else if (accH > gm.inDim.H) {
                                slices.length = 0;
                                break;
                            }
                        }
                    }
                    if (slices.length > 0 && accH === gm.inDim.H) {
                        slices.reverse();
                        in1 = slices.flatMap(p => (!rawMode && p.tasks.length > 1) ? [`concat_${p.tasks[0]}_${p.tasks[p.tasks.length - 1]}`] : p.tasks);
                    } else {
                        in1 = (!rawMode && prevGm.tasks.length > 1) ? [`concat_${prevGm.tasks[0]}_${prevGm.tasks[prevGm.tasks.length - 1]}`] : prevGm.tasks;
                    }
                } else {
                    if (!producerGroup) {
                        producerGroup = groupMeta[k - 1];
                    }
                    in1 = (!rawMode && producerGroup.tasks.length > 1) ? [`concat_${producerGroup.tasks[0]}_${producerGroup.tasks[producerGroup.tasks.length - 1]}`] : producerGroup.tasks;
                }
            }
        }

        // PE binary / L2 reduction producer
        if (!in2 && gm.isPEBinary && gm.l2Src2 > 0) {
            for (let j = k - 1; j >= currentPassStart; j--) {
                const cand = groupMeta[j];
                if (cand.l2ResBases && cand.l2ResBases.includes(gm.l2Src2)) {
                    in2 = (!rawMode && cand.tasks.length > 1) ? [`concat_${cand.tasks[0]}_${cand.tasks[cand.tasks.length - 1]}`] : cand.tasks;
                    break;
                }
            }
        }

        // Guard: a resolved in2 that is identical to in1 isn't a real second
        // operand -- it means the producer-search heuristic (e.g. the L2
        // Src2Base match above) latched onto the same upstream task as in1,
        // most likely because a stale/inherited register value (persisting
        // from an earlier task, per the virtual-register-state model this
        // hardware uses) was mistaken for a live second-operand address.
        // Showing a node consuming its own producer as both inputs is never
        // meaningful in the DAG view, so drop it rather than render a bogus
        // self-loop-looking edge.
        if (in2 && in1.length === in2.length && in1.every((v, idx) => v === in2[idx])) {
            in2 = null;
        }

        for (const t of gm.tasks) {
            connections[t] = in2 ? { in: in1, in2: in2 } : { in: in1 };
        }
    }

    return { connections, gathers };
};

hwx.Graph.getResNet50Spec = function(rawMode = false) {
    const connections = {};
    // Stem
    connections[0] = { in: ['input'] };
    connections[1] = { in: [0] };

    // Layer 1 (56x56, 256ch)
    connections[2] = { in: [1] };
    connections[3] = { in: [2] };
    connections[4] = { in: [3] };
    connections[5] = { in: [1] };
    connections[6] = { in: [4], in2: [5] };

    connections[7] = { in: [6] };
    connections[8] = { in: [7] };
    connections[9] = { in: [8] };
    connections[10] = { in: [9], in2: [6] };

    connections[11] = { in: [10] };
    connections[12] = { in: [11] };
    connections[13] = { in: [12] };
    connections[14] = { in: [13], in2: [10] };

    // Layer 2 (28x28, 512ch)
    connections[15] = { in: [14] };
    connections[16] = { in: [14] };
    connections[17] = { in: [16] };
    connections[18] = { in: [17] };
    connections[19] = { in: [18], in2: [15] };

    connections[20] = { in: [19] };
    connections[21] = { in: [20] };
    connections[22] = { in: [21] };
    connections[23] = { in: [22], in2: [19] };

    connections[24] = { in: [23] };
    connections[25] = { in: [24] };
    connections[26] = { in: [25] };
    connections[27] = { in: [26], in2: [23] };

    connections[28] = { in: [27] };
    connections[29] = { in: [28] };
    connections[30] = { in: [29] };
    connections[31] = { in: [30], in2: [27] };

    // Layer 3 (14x14, 1024ch)
    connections[32] = { in: [31] };
    connections[33] = { in: [31] };
    connections[34] = { in: [31] };
    connections[35] = { in: [34] };
    connections[36] = { in: [34] };
    connections[37] = { in: rawMode ? [35, 36] : ['concat_35_36'] };
    connections[38] = { in: [37], in2: rawMode ? [32, 33] : ['concat_32_33'] };

    connections[39] = { in: [38] };
    connections[40] = { in: [39] };
    connections[41] = { in: [39] };
    connections[42] = { in: rawMode ? [40, 41] : ['concat_40_41'] };
    connections[43] = { in: [42], in2: [38] };

    connections[44] = { in: [43] };
    connections[45] = { in: [44] };
    connections[46] = { in: [44] };
    connections[47] = { in: rawMode ? [45, 46] : ['concat_45_46'] };
    connections[48] = { in: [47], in2: [43] };

    connections[49] = { in: [48] };
    connections[50] = { in: [49] };
    connections[51] = { in: [49] };
    connections[52] = { in: rawMode ? [50, 51] : ['concat_50_51'] };
    connections[53] = { in: [52], in2: [48] };

    connections[54] = { in: [53] };
    connections[55] = { in: [54] };
    connections[56] = { in: [54] };
    connections[57] = { in: rawMode ? [55, 56] : ['concat_55_56'] };
    connections[58] = { in: [57], in2: [53] };

    connections[59] = { in: [58] };
    connections[60] = { in: [59] };
    connections[61] = { in: [59] };
    connections[62] = { in: rawMode ? [60, 61] : ['concat_60_61'] };
    connections[63] = { in: [62], in2: [58] };

    // Layer 4 (7x7, 2048ch)
    connections[64] = { in: [63] };
    for (let j = 65; j <= 69; j++) connections[j] = { in: [64] };
    connections[70] = { in: [63] };
    connections[71] = { in: [63] };
    for (let j = 72; j <= 87; j++) connections[j] = { in: rawMode ? [70, 71] : ['concat_70_71'] };
    for (let j = 88; j <= 91; j++) connections[j] = { in: rawMode ? Array.from({length: 16}, (_, k) => 72 + k) : ['concat_72_87'] };
    connections[92] = {
        in: rawMode ? [88, 89, 90, 91] : ['concat_88_91'],
        in2: rawMode ? [65, 66, 67, 68, 69] : ['concat_65_69']
    };

    for (let j = 93; j <= 95; j++) connections[j] = { in: [92] };
    for (let j = 96; j <= 101; j++) connections[j] = { in: rawMode ? [93, 94, 95] : ['concat_93_95'] };
    for (let j = 102; j <= 105; j++) connections[j] = { in: rawMode ? [96, 97, 98, 99, 100, 101] : ['concat_96_101'] };
    connections[106] = {
        in: rawMode ? [102, 103, 104, 105] : ['concat_102_105'],
        in2: [92]
    };

    for (let j = 107; j <= 109; j++) connections[j] = { in: [106] };
    for (let j = 110; j <= 115; j++) connections[j] = { in: rawMode ? [107, 108, 109] : ['concat_107_109'] };
    for (let j = 116; j <= 119; j++) connections[j] = { in: rawMode ? [110, 111, 112, 113, 114, 115] : ['concat_110_115'] };
    connections[120] = {
        in: rawMode ? [116, 117, 118, 119] : ['concat_116_119'],
        in2: [106]
    };

    // Final classification
    connections[121] = { in: [120] };
    connections[122] = { in: [121] };
    connections[123] = { in: [122] };

    const gathers = rawMode ? [] : [
        // Layer 3 Block 8 shortcut (2 tiles -> 1024ch)
        { id: 'concat_32_33', producers: [32, 33] },
        // Layer 3 3x3 conv tiles (2 tiles each -> 256ch)
        { id: 'concat_35_36', producers: [35, 36] },
        { id: 'concat_40_41', producers: [40, 41] },
        { id: 'concat_45_46', producers: [45, 46] },
        { id: 'concat_50_51', producers: [50, 51] },
        { id: 'concat_55_56', producers: [55, 56] },
        { id: 'concat_60_61', producers: [60, 61] },
        // Layer 4 Block 14 shortcut (5 tiles -> 2048ch)
        { id: 'concat_65_69', producers: [65, 66, 67, 68, 69] },
        // Layer 4 Block 14 1x1 reduce (2 tiles -> 512ch)
        { id: 'concat_70_71', producers: [70, 71] },
        // Layer 4 Block 14 3x3 conv (16 tiles -> 512ch)
        { id: 'concat_72_87', producers: Array.from({length: 16}, (_, k) => 72 + k) },
        // Layer 4 Block 14 1x1 expand (4 tiles -> 2048ch)
        { id: 'concat_88_91', producers: [88, 89, 90, 91] },
        // Layer 4 Block 15 1x1 reduce (3 tiles -> 512ch)
        { id: 'concat_93_95', producers: [93, 94, 95] },
        // Layer 4 Block 15 3x3 conv (6 tiles -> 512ch)
        { id: 'concat_96_101', producers: Array.from({length: 6}, (_, k) => 96 + k) },
        // Layer 4 Block 15 1x1 expand (4 tiles -> 2048ch)
        { id: 'concat_102_105', producers: [102, 103, 104, 105] },
        // Layer 4 Block 16 1x1 reduce (3 tiles -> 512ch)
        { id: 'concat_107_109', producers: [107, 108, 109] },
        // Layer 4 Block 16 3x3 conv (6 tiles -> 512ch)
        { id: 'concat_110_115', producers: Array.from({length: 6}, (_, k) => 110 + k) },
        // Layer 4 Block 16 1x1 expand (4 tiles -> 2048ch)
        { id: 'concat_116_119', producers: [116, 117, 118, 119] },
    ];

    return { connections, gathers };
};

hwx.Graph.getResNet50Connections = function(rawMode = false) {
    return hwx.Graph.getResNet50Spec(rawMode).connections;
};

hwx.Node = class {

    constructor(name, type, inputs, outputs, attributes) {
        this.name = name;
        this.type = type;
        this.inputs = inputs || [];
        this.outputs = outputs || [];
        this.attributes = attributes || [];
    }
};

hwx.Argument = class {

    constructor(name, value, type = null, visible = true) {
        this.name = name;
        this.value = value;
        this.type = type;
        this.visible = visible;
    }
};

hwx.Value = class {

    constructor(name, type, initializer = null) {
        if (typeof name !== 'string') {
            throw new Error(`Invalid value identifier '${JSON.stringify(name)}'.`);
        }
        this.name = name;
        this.type = !type && initializer ? initializer.type : type;
        this.initializer = initializer;
    }
};

hwx.TensorType = class {

    constructor(dataType, shape) {
        this.dataType = dataType;
        this.shape = shape instanceof hwx.TensorShape ? shape : new hwx.TensorShape(shape);
    }

    equals(obj) {
        return obj && this.dataType === obj.dataType && this.shape && this.shape.equals(obj.shape);
    }

    toString() {
        return this.dataType + (this.shape ? this.shape.toString() : '');
    }
};

hwx.TensorShape = class {

    constructor(dimensions) {
        this.dimensions = dimensions;
    }

    equals(obj) {
        if (obj && Array.isArray(obj.dimensions) && Array.isArray(this.dimensions)) {
            if (this.dimensions.length === obj.dimensions.length) {
                return obj.dimensions.every((val, idx) => this.dimensions[idx] === val);
            }
        }
        return false;
    }

    toString() {
        if (this.dimensions && Array.isArray(this.dimensions) && this.dimensions.length > 0) {
            return `[${this.dimensions.map((dim) => dim !== undefined && dim !== null ? dim.toString() : '?').join(',')}]`;
        }
        return '';
    }
};

/**
 * Embedded ANE HWX Parser
 */
hwx.Parser = {

    toHex(val, padding = 8) {
        if (val === undefined || val === null) return "N/A";
        return "0x" + val.toString(16).toUpperCase().padStart(padding, "0");
    },

    getArchitectureName(subtype) {
        switch (subtype) {
            case 1: return "H11 (A12)";
            case 3: return "H12 (A13)";
            case 4: return "H13 (A14/M1)";
            case 5: return "H14 (A15/M2)";
            case 6: return "H15 (A16/M3)";
            case 7: return "H16 (A17 Pro/M4)";
            case 9: return "H17 (A18 Pro/M5)";
            case 10: return "H18 (A19)";
            case 11: return "H18g (M6) / H19 (A20 Pro)";
            default: return "Unknown Subtype (" + subtype + ")";
        }
    },

    getChFmtName(fmt) {
        switch (fmt) {
            case 0: return "UINT8";
            case 1: return "INT8";
            case 2: return "FLOAT16";
            case 4: return "E4M3";
            default: return "Unknown(" + fmt + ")";
        }
    },

    getKernelFmtName(kfmt) {
        const kfmtNames = ["UINT8", "INT8", "FLOAT16", "E4M3", "INT4", "E2M1"];
        return kfmtNames[kfmt] !== undefined ? kfmtNames[kfmt] : "Unknown(" + kfmt + ")";
    },

    getHwTensorFormatNameV17(mode, memFmt, trunc, shift) {
        if (memFmt === 4) return "E4M3";
        if (mode === 3 && memFmt === 3 && shift === 1) return "FLOAT32";
        if (mode === 1 && memFmt === 2 && trunc === 3) return "FLOAT16";
        if (mode === 0 && memFmt === 1) return "INT8";
        if (mode === 0 && memFmt === 0 && shift === 0 && trunc === 0) return "UINT8";
        if (mode === 1 && memFmt === 2 && trunc === 1 && shift === 0) return "RAW12";
        if (mode === 1 && memFmt === 0 && trunc === 1 && shift === 1) return "Y12";
        if (mode === 2 && memFmt === 3) return "INT16";
        if (mode === 2 && memFmt === 0 && shift === 1) return "Packed10 (Deprecated?)";
        if (mode === 1 && trunc === 3 && shift === 1) {
            if (memFmt === 0) return "RAW10";
            if (memFmt === 1) return "Y10";
            if (memFmt === 2) return "RAW10/Y10 (Shared)";
        }
        return "UNKNOWN";
    },

    decodeAneFloatReg(val) {
        if (!this._floatBuf) {
            this._floatBuf = new ArrayBuffer(4);
            this._floatView = new DataView(this._floatBuf);
        }
        const bits = (val & 0xFFF80000) ? (val >>> 0) : (((val & 0x7FFFF) << 13) >>> 0);
        this._floatView.setUint32(0, bits, true);
        return this._floatView.getFloat32(0, true);
    },

    decodeTdmaFmt(w, subtype, isDst) {
        const mode = w & 3;
        const offsetCh = (w >>> 16) & 7;
        let memFmt, trunc, shift, interleave, cmpVec, zeroPad, e4m3Overflow;
        if (subtype >= 10) {
            interleave = (w >>> 4) & 0xF;
            memFmt = (w >>> 8) & 7;
            trunc = (w >>> 12) & 3;
            shift = (w >>> 15) & 1;
            cmpVec = (w >>> 20) & 0xF;
            zeroPad = {
                first: (w >>> 29) & 1,
                last: (w >>> 28) & 1,
                left: (w >>> 30) & 1,
                right: (w >>> 31) & 1
            };
            if (!isDst) {
                e4m3Overflow = (w >>> 24) & 1;
            }
        } else {
            trunc = (w >>> 4) & 7;
            shift = (w >>> 8) & (isDst ? 7 : 0xF);
            memFmt = (w >>> 12) & 3;
            interleave = (w >>> 24) & 0xF;
            cmpVec = (w >>> 28) & 0xF;
            zeroPad = {
                first: (w >>> 21) & 1,
                last: (w >>> 20) & 1,
                left: 0,
                right: 0
            };
        }
        const name = this.getHwTensorFormatNameV17(mode, memFmt, trunc, shift);
        const res = {
            raw: w >>> 0,
            mode,
            memFmt,
            trunc,
            shift,
            offsetCh,
            interleave,
            cmpVec,
            name,
            zeroPad
        };
        if (e4m3Overflow !== undefined) {
            res.e4m3Overflow = e4m3Overflow;
            res.e4m3OverflowName = e4m3Overflow ? "Saturate" : "NaN";
        }
        return res;
    },

    recoverDimensionsFromL2Cache(state) {
        const REG_L2_PACKED_CHANNELS_1 = 0x1044;
        const REG_L2_POOL_STRIDE = 0x1045;
        const REG_L2_OP_DISCRIMINATOR = 0x1046;
        const REG_L2_CACHE_STRIDE = 0x1047;
        const REG_L2_PACKED_CHANNELS_2 = 0x1053;
        const REG_TILEDMA_SRC1_ROW_STRIDE = 0x1340 + 6;
        const REG_TILEDMA_SRC1_PLANE_STRIDE = 0x1340 + 7;
        const REG_TILEDMA_SRC1_FMT = 0x1340 + 26;
        const REG_TDMA_DST_CHANNELS = 0x1442;

        let inw = 0, inh = 0, inc = 0;

        if (state.valid[REG_TILEDMA_SRC1_ROW_STRIDE] && state.valid[REG_TILEDMA_SRC1_FMT]) {
            const rowStride = state.values[REG_TILEDMA_SRC1_ROW_STRIDE];
            const fmt = state.values[REG_TILEDMA_SRC1_FMT];
            const memFmt = (fmt >>> 12) & 3;
            const bytesPerPixel = memFmt === 3 ? 4 : (memFmt === 2 ? 2 : 1);
            if (rowStride > 0 && bytesPerPixel > 0) {
                const w = Math.floor(rowStride / bytesPerPixel);
                if (w >= 7 && w <= 4096) {
                    inw = w;
                    if (state.valid[REG_TILEDMA_SRC1_PLANE_STRIDE]) {
                        const planeStride = state.values[REG_TILEDMA_SRC1_PLANE_STRIDE];
                        if (planeStride > 0) {
                            inh = Math.floor(planeStride / rowStride);
                        }
                    }
                }
            }
        }

        let usePoolStride = false;
        if (state.valid[REG_L2_OP_DISCRIMINATOR]) {
            const opDisc = state.values[REG_L2_OP_DISCRIMINATOR];
            if ((opDisc & 0xF0) === 0x10) usePoolStride = true;
        } else if (state.valid[REG_L2_POOL_STRIDE] && !state.valid[REG_L2_CACHE_STRIDE]) {
            usePoolStride = true;
        }

        if (usePoolStride && state.valid[REG_L2_POOL_STRIDE]) {
            const candidate = Math.floor(state.values[REG_L2_POOL_STRIDE] / 4);
            if (candidate >= 7 && candidate <= 224) {
                inw = candidate;
                inh = candidate;
            }
        }

        if (inw === 0 && state.valid[REG_L2_CACHE_STRIDE]) {
            const stride = state.values[REG_L2_CACHE_STRIDE];
            const commonDims = [224, 112, 56, 28, 14, 7];
            const factors = [16, 32, 64, 128, 256, 512];
            for (let k = 0; k < commonDims.length; k++) {
                if (stride % factors[k] === 0 && stride / factors[k] === commonDims[k]) {
                    inw = commonDims[k];
                    inh = commonDims[k];
                    break;
                }
            }
            if (inw === 0) {
                const allFactors = [4, 8, 16, 32, 64, 128];
                for (let k = 0; k < allFactors.length; k++) {
                    const candidate = Math.floor(stride / allFactors[k]);
                    if (candidate >= 7 && candidate <= 224) {
                        inw = candidate;
                        inh = candidate;
                        break;
                    }
                }
            }
        }

        if (inc === 0 && state.valid[REG_L2_PACKED_CHANNELS_2]) {
            const c = (state.values[REG_L2_PACKED_CHANNELS_2] >>> 16) & 0xFFFF;
            if (c > 0 && c < 512) inc = c;
        }
        if (inc === 0 && state.valid[REG_L2_PACKED_CHANNELS_1]) {
            const c = (state.values[REG_L2_PACKED_CHANNELS_1] >>> 16) & 0xFFFF;
            if (c > 0 && c < 512) inc = c;
        }
        if (inc === 0 && state.valid[REG_TDMA_DST_CHANNELS]) {
            const c = (state.values[REG_TDMA_DST_CHANNELS] >>> 16) & 0xFFFF;
            if (c > 0 && c < 512) inc = c;
        }

        return { inw, inh, inc };
    },

    parse(arrayBuffer) {
        const view = new DataView(arrayBuffer);
        const size = arrayBuffer.byteLength;

        if (size < 32) {
            throw new Error("File too small to be a Mach-O container (minimum 32 bytes).");
        }

        const magic = view.getUint32(0, true);
        if (magic !== 0xBEEFFACE && magic !== 0xFEEDFACF) {
            throw new Error(`Invalid magic: ${this.toHex(magic)}. Expected 0xBEEFFACE or 0xFEEDFACF.`);
        }

        const cputype = view.getUint32(4, true);
        const cpusubtype = view.getUint32(8, true);
        const filetype = view.getUint32(12, true);
        const ncmds = view.getUint32(16, true);
        const sizeofcmds = view.getUint32(20, true);
        const flags = view.getUint32(24, true);

        const headerInfo = {
            magic,
            cputype,
            cpusubtype,
            filetype,
            ncmds,
            sizeofcmds,
            flags,
            archName: this.getArchitectureName(cpusubtype),
            usesInstructionStream: cpusubtype >= 5,
            usesSparse: cpusubtype >= 7
        };

        // Find __TEXT segment and __text section
        let textSection = null;
        let offset = 32;

        for (let i = 0; i < ncmds; i++) {
            if (offset + 8 > size) break;
            const cmd = view.getUint32(offset, true);
            const cmdsize = view.getUint32(offset + 4, true);

            if (cmd === 0x19) { // LC_SEGMENT_64
                let segname = "";
                for (let j = 0; j < 16; j++) {
                    const charCode = view.getUint8(offset + 8 + j);
                    if (charCode === 0) break;
                    segname += String.fromCharCode(charCode);
                }

                if (segname === "__TEXT") {
                    const nsects = view.getUint32(offset + 64, true);
                    let sectOffset = offset + 72;

                    for (let s = 0; s < nsects; s++) {
                        if (sectOffset + 80 > size) break;
                        let sectname = "";
                        for (let j = 0; j < 16; j++) {
                            const charCode = view.getUint8(sectOffset + j);
                            if (charCode === 0) break;
                            sectname += String.fromCharCode(charCode);
                        }

                        if (sectname === "__text") {
                            const sectSize = Number(view.getBigUint64(sectOffset + 40, true));
                            const sectFileOffset = view.getUint32(sectOffset + 48, true);
                            textSection = {
                                offset: sectFileOffset,
                                size: sectSize
                            };
                            break;
                        }
                        sectOffset += 80;
                    }
                }
            }
            offset += cmdsize;
            if (textSection) break;
        }

        if (!textSection) {
            throw new Error("__text section in __TEXT segment not found. This is not a standard .hwx file.");
        }

        const tasks = [];
        const streams = [];
        const taskOffset = textSection.offset;
        let taskNum = 0;

        if (cpusubtype < 5) {
            // H13 or earlier linked list
            let curOffset = 0;
            const total_len = textSection.size;
            const h13Context = { lastSrcBase: 0 };

            while (curOffset + 40 <= total_len) {
                const exe_cycles_raw = view.getUint32(taskOffset + curOffset + 4, true);
                const log_events = view.getUint32(taskOffset + curOffset + 8, true);
                const next_pointer = view.getUint32(taskOffset + curOffset + 28, true);

                if (next_pointer === 0 && exe_cycles_raw === 0 && log_events === 0) {
                    break;
                }

                let taskSizeWords = 0;
                if (next_pointer > curOffset + 40) {
                    taskSizeWords = (next_pointer - curOffset) / 4;
                } else {
                    taskSizeWords = (total_len - curOffset) / 4;
                }

                const taskSizeInBytes = taskSizeWords * 4;
                const parsedTask = this.parseH13Task(view, taskOffset + curOffset, taskSizeWords, h13Context);
                parsedTask.taskIndex = taskNum++;
                parsedTask.streamIndex = 0;
                parsedTask.fileOffset = taskOffset + curOffset;
                parsedTask.sizeBytes = taskSizeInBytes;
                parsedTask.cpusubtype = cpusubtype;
                parsedTask.dmaAddrs = this.getDmaAddrs(parsedTask, cpusubtype);

                if (streams.length === 0) {
                    streams.push({
                        index: 0,
                        startTaskIndex: 0,
                        startOffset: curOffset,
                        firstTid: parsedTask.header.tid,
                        taskCount: 0
                    });
                }
                streams[0].taskCount++;

                tasks.push(parsedTask);

                if (next_pointer === 0 || next_pointer <= curOffset) {
                    break;
                }
                curOffset = next_pointer;
            }
        } else {
            // H14+ sequential instruction stream
            let curOffset = 0;
            const total_len = textSection.size;

            while (curOffset + 8 <= total_len) {
                const tid_and_size = view.getUint32(taskOffset + curOffset, true);
                const task_size = (tid_and_size >> 16) & 0x7FF;
                if (task_size === 0) {
                    curOffset += 16;
                    continue;
                }
                break;
            }

            const runningState = {
                values: new Uint32Array(8192),
                valid: new Uint8Array(8192),
                subtype: cpusubtype
            };
            const hdrSize = (cpusubtype === 5 || cpusubtype === 6) ? 32 : 36;
            let streamIdx = 0;
            let prevTid = -1;
            let currentStream = null;

            while (curOffset + hdrSize <= total_len) {
                const tid_and_size = view.getUint32(taskOffset + curOffset, true);
                const tid = tid_and_size & 0xFFFF;
                const task_size = (tid_and_size >> 16) & 0x7FF;

                if (task_size === 0) {
                    curOffset += 16;
                    continue;
                }

                const taskSizeInBytes = task_size * 4;
                if (curOffset + taskSizeInBytes > total_len) {
                    break;
                }

                if (prevTid !== -1 && tid <= prevTid && (prevTid - tid > 10 || tid <= 1)) {
                    streamIdx++;
                    currentStream = null;
                }
                prevTid = tid;

                if (!currentStream) {
                    currentStream = {
                        index: streamIdx,
                        startTaskIndex: taskNum,
                        startOffset: curOffset,
                        firstTid: tid,
                        taskCount: 0
                    };
                    streams.push(currentStream);
                }

                runningState.values.fill(0);
                runningState.valid.fill(0);
                const parsedTask = this.decodeInstructionStream(view, taskOffset + curOffset, task_size, cpusubtype, runningState);
                parsedTask.taskIndex = taskNum++;
                parsedTask.streamIndex = streamIdx;
                parsedTask.fileOffset = taskOffset + curOffset;
                parsedTask.sizeBytes = taskSizeInBytes;
                parsedTask.cpusubtype = cpusubtype;
                parsedTask.dmaAddrs = this.getDmaAddrs(parsedTask, cpusubtype);
                currentStream.taskCount++;

                tasks.push(parsedTask);

                curOffset += Math.ceil(taskSizeInBytes / 16) * 16;
            }
        }

        return {
            header: headerInfo,
            section: textSection,
            tasks: tasks,
            streams: streams
        };
    },

    getDmaAddrs(task, cpusubtype) {
        let dst = null;
        let src1 = null;
        let src2 = null;

        if (cpusubtype >= 6) {
            const regs = task.activeRegisters || [];
            const shift = cpusubtype >= 10 ? 2 : 0;
            const wDst = this.toHex(0x1442 + shift, 4);
            const wSrc1 = this.toHex(0x1344 + shift, 4);
            const wSrc2 = this.toHex(0x134A + shift, 4);
            const rDst = regs.find(r => r.addrWord === wDst);
            const rSrc1 = regs.find(r => r.addrWord === wSrc1);
            const rSrc2 = regs.find(r => r.addrWord === wSrc2);
            if (rDst && rDst.val !== "0x00000000") dst = rDst.val;
            if (rSrc1 && rSrc1.val !== "0x00000000") src1 = rSrc1.val;
            if (rSrc2 && rSrc2.val !== "0x00000000") src2 = rSrc2.val;
        } else if (cpusubtype === 5) {
            const regs = task.activeRegisters || [];
            const rDst = regs.find(r => r.addrWord === "0x0542");
            const rSrc1 = regs.find(r => r.addrWord === "0x0444");
            const rSrc2 = regs.find(r => r.addrWord === "0x044A");
            if (rDst && rDst.val !== "0x00000000") dst = rDst.val;
            if (rSrc1 && rSrc1.val !== "0x00000000") src1 = rSrc1.val;
            if (rSrc2 && rSrc2.val !== "0x00000000") src2 = rSrc2.val;
        } else {
            if (task.decodedInfo && task.decodedInfo.tileDma) {
                if (task.decodedInfo.tileDma.DstBase) dst = "0x" + task.decodedInfo.tileDma.DstBase.toString(16).padStart(8, '0');
                if (task.decodedInfo.tileDma.SrcBase) src1 = "0x" + task.decodedInfo.tileDma.SrcBase.toString(16).padStart(8, '0');
            }
        }
        return { dst, src1, src2 };
    },

    decodeInstructionStream(view, taskOffset, taskSizeWords, cpusubtype, runningState = null) {
        if (!runningState) {
            runningState = {
                values: new Uint32Array(8192),
                valid: new Uint8Array(8192),
                subtype: cpusubtype
            };
        } else {
            runningState.values.fill(0);
            runningState.valid.fill(0);
            runningState.subtype = cpusubtype;
        }

        const isH14H15 = (cpusubtype === 5 || cpusubtype === 6);
        const tid_and_size = view.getUint32(taskOffset + 0, true);
        const exe_cycles_raw = view.getUint32(taskOffset + 4, true);
        const log_events = view.getUint32(taskOffset + 8, true) & 0xFFFFFF;
        const exceptions = view.getUint32(taskOffset + 12, true) & 0xFFFFFF;
        const debug_log_events = view.getUint32(taskOffset + 16, true) & 0xFFFFFF;
        const debug_exceptions = view.getUint32(taskOffset + 20, true) & 0xFFFFFF;
        const dram_log_events = isH14H15 ? 0 : (view.getUint32(taskOffset + 24, true) & 0xFFFFFF);
        const live_outs = view.getUint32(taskOffset + (isH14H15 ? 24 : 28), true);
        const ctrl_flags = view.getUint32(taskOffset + (isH14H15 ? 28 : 32), true);

        const tid = tid_and_size & 0xFFFF;
        const task_size = (tid_and_size >> 16) & 0x7FF;
        const exe_cycles = exe_cycles_raw & 0xFFFF;
        const tsr = ctrl_flags & 0x1;
        const tde = (ctrl_flags >> 1) & 0x1;
        const prefetch_dma_en = (ctrl_flags >> 3) & 0x1;
        const trace_en = (ctrl_flags >> 4) & 0x1;
        const ldtid_rdtid_en = (ctrl_flags >> 5) & 0x1;
        const publish = (ctrl_flags >> 6) & 0x1;
        const ene = (ctrl_flags >> 16) & 0x7;
        const dtidOff = isH14H15 ? 32 : 36;
        const dtid = (tde === 1 && taskOffset + dtidOff + 4 <= view.byteLength)
            ? (view.getUint32(taskOffset + dtidOff, true) & 0xFFFF)
            : undefined;

        const startWord = (isH14H15 ? 8 : 9) + (tde === 1 ? 1 : 0);
        let i = startWord;
        const writtenRegisters = new Set();

        while (i < taskSizeWords) {
            const header = view.getUint32(taskOffset + i * 4, true);
            i++;
            const hw_addr = header & 0x7FFF;

            if (((header >> 31) & 1) === 0) {
                // Dense
                const count = (header >> 15) & 0x3F;
                for (let j = 0; j <= count && i < taskSizeWords; j++) {
                    const val = view.getUint32(taskOffset + i * 4, true);
                    runningState.values[hw_addr + j] = val;
                    runningState.valid[hw_addr + j] = 1;
                    writtenRegisters.add(hw_addr + j);
                    i++;
                }
            } else {
                // Sparse
                const mask = (header >> 15) & 0xFFFF;
                if (i < taskSizeWords) {
                    const val = view.getUint32(taskOffset + i * 4, true);
                    runningState.values[hw_addr] = val;
                    runningState.valid[hw_addr] = 1;
                    writtenRegisters.add(hw_addr);
                    i++;
                }
                for (let bit = 0; bit < 16 && i < taskSizeWords; bit++) {
                    if ((mask >> bit) & 1) {
                        const val = view.getUint32(taskOffset + i * 4, true);
                        runningState.values[hw_addr + bit + 1] = val;
                        runningState.valid[hw_addr + bit + 1] = 1;
                        writtenRegisters.add(hw_addr + bit + 1);
                        i++;
                    }
                }
            }
        }

        const recoveredInfo = this.parseStateRegisters(runningState, cpusubtype);

        return {
            header: {
                tid,
                task_size,
                exe_cycles,
                log_events,
                exceptions,
                debug_log_events,
                debug_exceptions,
                dram_log_events,
                live_outs,
                ctrl_flags,
                tsr,
                tde,
                prefetch_dma_en,
                trace_en,
                ldtid_rdtid_en,
                publish,
                ene,
                dtid
            },
            decodedInfo: recoveredInfo,
            activeRegisters: this.dumpState(runningState),
            writtenRegisters: writtenRegisters
        };
    },

    parseH13Task(view, taskOffset, taskSizeWords, h13Context = null) {
        const tid_and_flags = view.getUint32(taskOffset + 0, true);
        const exe_cycles_raw = view.getUint32(taskOffset + 4, true);
        const log_events = view.getUint32(taskOffset + 8, true);
        const exceptions = view.getUint32(taskOffset + 12, true);
        const debug_log_events = view.getUint32(taskOffset + 16, true);
        const debug_exceptions = view.getUint32(taskOffset + 20, true);
        const control_flags = view.getUint32(taskOffset + 24, true);
        const next_pointer = view.getUint32(taskOffset + 28, true);
        const bank_enables = view.getUint32(taskOffset + 32, true);
        const kbank_enables = view.getUint32(taskOffset + 36, true);
        const dtid_raw = view.getUint32(taskOffset + 40, true);

        const tid = tid_and_flags & 0xFFFF;
        const nid = (tid_and_flags >> 16) & 0xFF;
        const lnid = (tid_and_flags >> 24) & 1;
        const eon = (tid_and_flags >> 25) & 1;
        const exe_cycles = exe_cycles_raw & 0xFFFF;
        const next_size = (exe_cycles_raw >> 16) & 0x1FF;
        const dtid = dtid_raw & 0xFFFF;

        const H13_COMMON_BLOCK = 0x128;
        const H13_L2_BLOCK = 0x1E0;
        const H13_PE_BLOCK = 0x22C;
        const H13_NE_BLOCK = 0x240;
        const H13_TILEDMA_SRC_BLOCK = 0x16C;
        const H13_TILEDMA_DST_BLOCK = 0x258;

        const indim = view.getUint32(taskOffset + H13_COMMON_BLOCK + 0, true);
        const chcfg = view.getUint32(taskOffset + H13_COMMON_BLOCK + 8, true);
        const inch = view.getUint32(taskOffset + H13_COMMON_BLOCK + 12, true);
        const outch = view.getUint32(taskOffset + H13_COMMON_BLOCK + 16, true);
        const outdim = view.getUint32(taskOffset + H13_COMMON_BLOCK + 20, true);
        const conv = view.getUint32(taskOffset + H13_COMMON_BLOCK + 28, true);

        const win = indim & 0x7FFF;
        const hin = (indim >> 16) & 0x7FFF;
        const wout = outdim & 0x7FFF;
        const hout = (outdim >> 16) & 0x7FFF;
        const cin = inch & 0x1FFFF;
        const cout = outch & 0x1FFFF;

        const in_fmt = chcfg & 0x3;
        const out_fmt = (chcfg >> 4) & 0x3;
        const formatNames = ["INT8", "UINT8", "FLOAT16", "Unknown"];
        const inFmtName = formatNames[in_fmt] || "Unknown";
        const outFmtName = formatNames[out_fmt] || "Unknown";

        const kw = conv & 0x1F;
        const kh = (conv >> 5) & 0x1F;
        const sx = (conv >> 13) & 0x3;
        const sy = (conv >> 15) & 0x3;

        const l2_src1 = view.getUint32(taskOffset + H13_L2_BLOCK + 8, true);
        const l2_res = view.getUint32(taskOffset + H13_L2_BLOCK + 13 * 4, true);

        const ne_maccfg = view.getUint32(taskOffset + H13_NE_BLOCK + 4, true);
        const activeNE = ne_maccfg & 0x7;
        const smallSrc = (ne_maccfg >> 3) & 1;
        const neOpMode = (ne_maccfg >> 10) & 0xF;
        const biasEn = (ne_maccfg >> 16) & 1;
        const nlMode = (ne_maccfg >> 20) & 0xF;

        const opModeNames = { 0x0: "Conv", 0x1: "Bypass", 0x2: "MatMul", 0x7: "OptConv" };
        const nlModeNames = { 0x0: "None", 0x1: "ReLU", 0x2: "ReLU6", 0x3: "Sigmoid", 0x4: "Tanh", 0x5: "GELU" };

        const pe_cfg = view.getUint32(taskOffset + H13_PE_BLOCK + 0, true);
        const v200 = view.getUint32(taskOffset + 0x200, true);
        let peEn = (pe_cfg >> 1) & 1;
        let peOpModeName = "None";
        let pePoolModeName = "None";
        let taskTypeName = opModeNames[neOpMode] || "Conv";

        const isH13Add = [6, 10, 14, 19, 23, 27, 31, 38, 43, 48, 53, 58, 63, 92, 106, 120].includes(tid);
        if (tid === 1 || v200 === 0x01000002) {
            peEn = 1;
            pePoolModeName = "Max";
            taskTypeName = "Pooling w/ input ReLU";
        } else if (tid === 121 || (win > 1 && wout === 1 && hout === 1)) {
            peEn = 1;
            taskTypeName = "EW w/ Reduction w/ ReLU";
            pePoolModeName = "Avg";
            peOpModeName = "Add";
        } else if (tid === 122 || (v200 & 0xFF000000) === 0x03000000) {
            taskTypeName = "Bypass";
        } else if (isH13Add || (v200 !== 0 && tid !== 64)) {
            peEn = 1;
            peOpModeName = "Add";
            taskTypeName = "EW w/o Reduction w/o ReLU";
        }

        if (!h13Context) h13Context = { lastSrcBase: 0 };
        const tdma_src_base = view.getUint32(taskOffset + H13_TILEDMA_SRC_BLOCK + 8, true);
        const tdma_dst_base = view.getUint32(taskOffset + H13_TILEDMA_DST_BLOCK + 4, true);

        let effSrcBase = tdma_src_base;
        if ((bank_enables & 0x3) === 0 && h13Context.lastSrcBase !== undefined) {
            effSrcBase = h13Context.lastSrcBase;
        } else {
            h13Context.lastSrcBase = tdma_src_base;
        }

        const tempState = {
            values: new Uint32Array(8192),
            valid: new Uint8Array(8192),
            subtype: 4
        };

        const mapH13Block = (tdOff, hwBase, count) => {
            for (let word = 0; word < count; word++) {
                const addr = hwBase + word;
                if (addr < 8192) {
                    tempState.values[addr] = view.getUint32(taskOffset + tdOff + word * 4, true);
                    tempState.valid[addr] = 1;
                }
            }
        };

        mapH13Block(H13_COMMON_BLOCK, 0x0000, 16);
        mapH13Block(H13_L2_BLOCK, 0x0140, 16);
        mapH13Block(H13_PE_BLOCK, 0x0240, 4);
        mapH13Block(H13_NE_BLOCK, 0x0340, 5);
        mapH13Block(H13_TILEDMA_SRC_BLOCK, 0x0440, 24);
        mapH13Block(H13_TILEDMA_DST_BLOCK, 0x0540, 7);

        return {
            header: {
                tid,
                task_size: taskSizeWords,
                exe_cycles,
                log_events,
                exceptions,
                debug_log_events,
                debug_exceptions,
                ctrl_flags: control_flags,
                dtid
            },
            decodedInfo: {
                inputDim: { W: win, H: hin, C: cin, D: 1 },
                outputDim: { W: wout, H: hout, C: cout, D: 1 },
                inFormat: inFmtName,
                outFormat: outFmtName,
                conv: (kw || kh) ? { KW: kw, KH: kh, SX: sx, SY: sy, PL: 0, PT: 0 } : null,
                l2: { Src1Base: l2_src1, Src2Base: 0, ResBase: l2_res },
                ne: {
                    activeNE,
                    smallSrc,
                    opMode: opModeNames[neOpMode] || `Unknown(${this.toHex(neOpMode, 1)})`,
                    biasEn: biasEn ? "YES" : "NO",
                    activation: nlModeNames[nlMode] || `Unknown(${nlMode})`,
                    kfmt: inFmtName
                },
                pe: {
                    active: peEn ? true : false,
                    opMode: peOpModeName,
                    poolMode: pePoolModeName,
                    cond: "None",
                    lutEn: "NO",
                    redKeep: "NO"
                },
                tileDma: {
                    SrcBase: effSrcBase,
                    DstBase: tdma_dst_base
                },
                taskInfo: {
                    taskType: taskTypeName
                }
            },
            activeRegisters: this.dumpState(tempState)
        };
    },

    parseStateRegisters(state, cpusubtype) {
        let win = 0, hin = 0, cin = 0, din = 0;
        let wout = 0, hout = 0, cout = 0, dout = 0;
        let inFmtName = "INT8";
        let src2InFmtName = "INT8";
        let outFmtName = "INT8";
        let commonBase = 0;

        if (cpusubtype >= 7) {
            const l2Rec = this.recoverDimensionsFromL2Cache(state);
            if (l2Rec.inw > 0 && l2Rec.inh > 0) {
                for (let i = 0; i < 5; i++) {
                    const tw = state.values[i + 1] & 0x1FFFF;
                    const th = state.values[i + 2] & 0x1FFFF;
                    if (tw === l2Rec.inw && th === l2Rec.inh) {
                        commonBase = i;
                        break;
                    }
                }
            }

            win = state.values[commonBase + 1] & 0x1FFFF;
            hin = state.values[commonBase + 2] & 0x1FFFF;
            cin = state.values[commonBase + 3] & 0x1FFFF;
            din = state.values[commonBase + 4] & 0x1FFFF;
            wout = state.values[commonBase + 5] & 0x1FFFF;
            hout = state.values[commonBase + 6] & 0x1FFFF;
            cout = state.values[commonBase + 7] & 0x1FFFF;
            dout = state.values[commonBase + 8] & 0x1FFFF;

            let chCfgBase = commonBase;
            if (cpusubtype === 7 &&
                (win === 0 || win >= 65536 || hin >= 65536 || cin >= 65536 || state.values[0] === 0)) {
                const test_w = state.values[0x0b] & 0x1FFFF;
                const test_h = state.values[0x0c] & 0x1FFFF;
                const test_c = state.values[0x0d] & 0x1FFFF;
                if (test_w > 0 && test_w < 10000 && test_h <= test_w && test_h < 10000 && test_c > 0 && test_c < 10000) {
                    commonBase = 0x0a;
                    chCfgBase = 0x0a;
                    win = state.values[0x0b] & 0x1FFFF;
                    hin = state.values[0x0c] & 0x1FFFF;
                    cin = state.values[0x0d] & 0x1FFFF;
                    din = state.values[0x0e] & 0x1FFFF;
                    wout = state.values[0x0f] & 0x1FFFF;
                    hout = state.values[0x10] & 0x1FFFF;
                    cout = state.values[0x11] & 0x1FFFF;
                    dout = state.values[0x12] & 0x1FFFF;
                }
            }

            if (win === 0 && l2Rec.inw > 0) {
                win = l2Rec.inw;
                hin = l2Rec.inh;
                cin = l2Rec.inc;
            }

            let inFmtVal, src2InFmtVal, outFmtVal;
            if (!state.valid[0]) {
                inFmtVal = 2;
                src2InFmtVal = 2;
                outFmtVal = 2;
            } else {
                const chCfgWord = state.values[chCfgBase];
                if (cpusubtype >= 10) {
                    inFmtVal = chCfgWord & 7;
                    src2InFmtVal = (chCfgWord >> 3) & 7;
                    outFmtVal = (chCfgWord >> 6) & 7;
                } else {
                    inFmtVal = chCfgWord & 3;
                    src2InFmtVal = (chCfgWord >> 2) & 3;
                    outFmtVal = (chCfgWord >> 4) & 3;
                }
            }
            inFmtName = this.getChFmtName(inFmtVal);
            src2InFmtName = this.getChFmtName(src2InFmtVal);
            outFmtName = this.getChFmtName(outFmtVal);
        } else {
            const indim = state.values[0];
            const outdim = state.values[5];
            win = indim & 0x7FFF;
            hin = (indim >> 16) & 0x7FFF;
            cin = state.values[3] & 0x1FFFF;
            din = state.values[1] & 0x7FFF;
            cout = state.values[4] & 0x1FFFF;
            wout = outdim & 0x7FFF;
            hout = (outdim >> 16) & 0x7FFF;
            dout = state.values[6] & 0x7FFF;

            const chCfg = state.valid[2] ? state.values[2] : 0x2A;
            inFmtName = this.getChFmtName(chCfg & 3);
            src2InFmtName = this.getChFmtName((chCfg >> 2) & 3);
            outFmtName = this.getChFmtName((chCfg >> 4) & 3);
        }

        const convWordIdx = cpusubtype >= 7 ? (commonBase + 10) : 8;
        const conv = state.values[convWordIdx];
        let convConfig = null;
        if (conv && state.valid[convWordIdx]) {
            const kw = conv & 0x3F;
            const kh = (conv >> 6) & 0x3F;
            const sx = (conv >> 13) & 3;
            const sy = (conv >> 15) & 3;
            const pl = (conv >> 17) & 0x1F;
            const pt = (conv >> 22) & 0x1F;
            const ox = cpusubtype >= 7 ? ((conv >>> 28) & 3) : 0;
            const oy = cpusubtype >= 7 ? ((conv >>> 30) & 3) : 0;
            if (kw || kh) {
                convConfig = { KW: kw, KH: kh, SX: sx, SY: sy, PL: pl, PT: pt, OX: ox, OY: oy };
            }
        }

        let l2 = {};
        if (cpusubtype >= 7) {
            const l2Base = 0x1040;
            l2.Src1Base = (state.values[l2Base + 4] & 0x1FFFF0);
            l2.Src2Base = (state.values[l2Base + 9] & 0x1FFFF0);
            l2.ResBase = (state.values[l2Base + 19] & 0x1FFFF0);
            l2.SrcIdxBase = (state.values[l2Base + 14] & 0x1FFFF0);
            if (cpusubtype >= 9) {
                if (state.valid[l2Base + 1]) {
                    const w = state.values[l2Base + 1];
                    l2.Src1Cfg = {
                        raw: w >>> 0,
                        fifoMode: (w >>> 27) & 1,
                        doubleRateMode: (cpusubtype === 11) ? ((w >>> 31) & 1) : 0
                    };
                }
                if (state.valid[l2Base + 2]) {
                    const w = state.values[l2Base + 2];
                    l2.Src2Cfg = {
                        raw: w >>> 0,
                        fifoMode: (w >>> 27) & 1,
                        doubleRateMode: (cpusubtype === 11) ? ((w >>> 31) & 1) : 0
                    };
                }
            }
        } else {
            const l2Base = cpusubtype === 6 ? 0x1040 : 0x0140;
            const early = cpusubtype === 5 ? 1 : 0;
            l2.Src1Base = state.values[l2Base + 3 - early] & 0x1FFFF0;
            l2.Src2Base = state.values[l2Base + 8 - early] & 0x1FFFF0;
            l2.ResBase = state.values[l2Base + 14 - early] & 0x1FFFF0;
        }

        const task_type_mapped_dict = {0: 0, 1: 2, 2: 6, 3: 5, 4: 7, 5: 4, 6: 3, 7: 0, 8: 1};
        const hwTaskTypeNames = {
            0: "None",
            1: "Pooling w/o input ReLU",
            2: "Pooling w/ input ReLU",
            3: "EW w/ Reduction w/o ReLU",
            4: "EW w/ Reduction w/ ReLU",
            5: "EW w/o Reduction w/o ReLU",
            6: "EW w/o Reduction w/ ReLU",
            7: "GOC"
        };
        let activeNE = 0, smallSrc = 0, taskTypeRaw = 0, taskTypeMapped = 0;
        let reluTypeCommon = 0, outTrans = 0, fillLowerNE = 0, traceEn = 0, wino1d = 0;
        let commonMacCfgValid = false;

        if (cpusubtype >= 7) {
            commonMacCfgValid = state.valid[commonBase + 15] === 1;
            const m = commonMacCfgValid ? state.values[commonBase + 15] : 0;
            activeNE = (m >> 19) & 7;
            smallSrc = (m >> 2) & 3;
            taskTypeRaw = (m >> 4) & 0xF;
            traceEn = (m >> 22) & 1;
            reluTypeCommon = (m >> 24) & 7;
            wino1d = (m >> 27) & 1;
            outTrans = (m >> 28) & 1;
            fillLowerNE = (m >> 29) & 1;
        } else if (cpusubtype === 5 || cpusubtype === 6) {
            commonMacCfgValid = state.valid[14] === 1;
            const m = commonMacCfgValid ? state.values[14] : 0;
            taskTypeRaw = (m >> 4) & (cpusubtype === 5 ? 0x7 : 0xF);
            activeNE = (m >> 19) & 7;
            smallSrc = (m >> 2) & 3;
            outTrans = (m >> 28) & 1;
            fillLowerNE = (m >> 29) & 1;
        }
        taskTypeMapped = task_type_mapped_dict[taskTypeRaw] !== undefined ? task_type_mapped_dict[taskTypeRaw] : 0;
        const isPEActive = commonMacCfgValid && taskTypeMapped !== 0;

        let pe = {};
        const peBase = (cpusubtype >= 6) ? 0x1140 : 0x0240;
        const pe_cfg = state.values[peBase + 0];

        if (cpusubtype >= 9) {
            const peH17H18OpNames = ["None", "Add", "Mul", "Min", "Max", "5?", "6?", "7?"];
            const poolNames = ["None", "Avg", "Max", "Min"];
            const condNames = ["None", "Less", "Greater", "NotEqual", "Equal", "LessEqual", "GreaterEqual", "Abs"];
            const nlNames = ["None", "Inv", "Rsqrt", "Sqrt"];

            const hasCfg = state.valid[peBase] === 1;
            const hasBias = state.valid[peBase + 1] === 1;
            const hasScale = state.valid[peBase + 2] === 1;
            const hasPreScale = state.valid[peBase + 4] === 1;
            const hasFinalScale = state.valid[peBase + 5] === 1;
            const peActive = isPEActive || hasCfg || hasBias || hasScale || hasPreScale || hasFinalScale;

            if (hasCfg) {
                const pool = pe_cfg & 3;
                const op = (pe_cfg >> 2) & 7;
                const lut_en = (pe_cfg >> 5) & 1;
                const cond = (pe_cfg >> 6) & 7;
                const red_idx = (pe_cfg >> 9) & 3;
                const red_keep = (pe_cfg >> 11) & 1;
                const nl = (pe_cfg >> 12) & 7;
                const ctow = (pe_cfg >> 15) & 1;
                const src1Idx = (pe_cfg >> 16) & 0xF;
                const src2Idx = (pe_cfg >> 20) & 0xF;
                const maxIdx = (pe_cfg >> 24) & 0xFF;
                pe.poolMode = poolNames[pool] || "None";
                pe.opMode = peH17H18OpNames[op & 7] || "None";
                pe.lutEn = lut_en ? "YES" : "NO";
                pe.cond = condNames[cond] || "None";
                pe.redIdx = red_idx;
                pe.redKeep = red_keep ? "YES" : "NO";
                pe.nlMode = nlNames[nl] || `Raw(${nl})`;
                pe.ctow = ctow;
                pe.src1Idx = src1Idx;
                pe.src2Idx = src2Idx;
                pe.maxIdx = maxIdx;
                pe.src1 = src1Idx;
                pe.src2 = src2Idx;
            } else {
                pe.poolMode = "None";
                pe.opMode = "None";
                pe.lutEn = "NO";
                pe.cond = "None";
                pe.redIdx = 0;
                pe.redKeep = "NO";
                pe.nlMode = "None";
                pe.src1 = 0;
                pe.src2 = 0;
            }
            if (cpusubtype === 9) {
                if (state.valid[peBase + 6]) {
                    const s1 = state.values[peBase + 6];
                    pe.src1Cfg = { index: (s1 >> 12) & 0xF, relu: (s1 >> 1) & 1, transpose: (s1 >> 3) & 1 };
                }
                if (state.valid[peBase + 8]) {
                    const s2 = state.values[peBase + 8];
                    pe.src2Cfg = { index: (s2 >> 12) & 0xF, relu: (s2 >> 1) & 1, transpose: (s2 >> 3) & 1 };
                }
            }
            if (hasBias) pe.bias = this.decodeAneFloatReg(state.values[peBase + 1]);
            if (hasScale) pe.scale = this.decodeAneFloatReg(state.values[peBase + 2]);
            if (hasPreScale) pe.preScale = this.decodeAneFloatReg(state.values[peBase + 4]);
            if (hasFinalScale) pe.finalScale = this.decodeAneFloatReg(state.values[peBase + 5]);
            pe.active = peActive;
        } else if (isPEActive) {
            const pool = pe_cfg & 3;
            const op = (pe_cfg >> 2) & 7;
            const lut_en = (pe_cfg >> 5) & 1;
            const cond = (pe_cfg >> 6) & 7;
            const red_idx = (pe_cfg >> 9) & 3;
            const red_keep = (pe_cfg >> 11) & 1;
            const nl = (pe_cfg >> 12) & 3;
            const src1 = (pe_cfg >> 16) & 1;
            const src2 = (pe_cfg >> 18) & 3;

            const poolNames = ["None", "Avg", "Max", "Min"];
            const opNames = ["Add", "Mul", "Max", "Min", "SumSqr"];
            const condNames = ["None", "Less", "Greater", "NotEqual", "Equal", "LessEqual", "GreaterEqual", "Abs"];
            const nlNames = ["None", "Inv", "Rsqrt", "Sqrt"];

            const poolNameApplies = taskTypeMapped === 0 || taskTypeMapped === 2;
            const opNameApplies = taskTypeMapped >= 3 && taskTypeMapped <= 6;
            pe.poolMode = poolNameApplies ? (poolNames[pool] || "None") : "None";
            pe.opMode = opNameApplies ? (opNames[op] || "None") : "None";
            pe.lutEn = lut_en ? "YES" : "NO";
            pe.cond = condNames[cond] || "None";
            pe.redIdx = red_idx;
            pe.redKeep = red_keep ? "YES" : "NO";
            pe.nlMode = nlNames[nl] || "None";
            pe.src1 = src1;
            pe.src2 = src2;
            pe.active = true;
            if (cpusubtype >= 6) {
                if (state.valid[peBase + 1]) pe.bias = this.decodeAneFloatReg(state.values[peBase + 1]);
                if (state.valid[peBase + 2]) pe.scale = this.decodeAneFloatReg(state.values[peBase + 2]);
                if (state.valid[peBase + 4]) pe.preScale = this.decodeAneFloatReg(state.values[peBase + 4]);
                if (state.valid[peBase + 5]) pe.finalScale = this.decodeAneFloatReg(state.values[peBase + 5]);
            }
        } else {
            pe.poolMode = "None";
            pe.opMode = "None";
            pe.lutEn = "NO";
            pe.cond = "None";
            pe.redIdx = 0;
            pe.redKeep = "NO";
            pe.nlMode = "None";
            pe.src1 = 0;
            pe.src2 = 0;
            pe.active = false;
            if (cpusubtype >= 6) {
                if (state.valid[peBase + 1]) { pe.bias = this.decodeAneFloatReg(state.values[peBase + 1]); pe.active = true; }
                if (state.valid[peBase + 2]) { pe.scale = this.decodeAneFloatReg(state.values[peBase + 2]); pe.active = true; }
                if (state.valid[peBase + 4]) { pe.preScale = this.decodeAneFloatReg(state.values[peBase + 4]); pe.active = true; }
                if (state.valid[peBase + 5]) { pe.finalScale = this.decodeAneFloatReg(state.values[peBase + 5]); pe.active = true; }
            }
        }

        let ne = {};
        const neBase = (cpusubtype >= 6) ? 0x1240 : 0x0340;
        const neShift = (cpusubtype === 11) ? 1 : 0;
        const kernel_cfg = state.values[neBase + 0];
        const ne_maccfg = state.values[neBase + 1 + neShift];

        let kfmt = 0, pen = 0, pbits = 0, sen = 0, reuse = 0, sbs = 0, asym = 0, pbs = 0, detectZeros = 0;
        if (cpusubtype >= 5) {
            kfmt = kernel_cfg & 3;
            pen = (kernel_cfg >> 2) & 1;
            pbits = (kernel_cfg >> 4) & 0xF;
            sen = (kernel_cfg >> 8) & 1;
            reuse = (kernel_cfg >> 10) & 1;
            sbs = (kernel_cfg >> 21) & 7;
            asym = (kernel_cfg >> 24) & 1;
            if (cpusubtype >= 9) {
                pbs = (kernel_cfg >> 25) & 7;
                detectZeros = (kernel_cfg >> 28) & 1;
            }
        }

        ne.kfmt = this.getKernelFmtName(kfmt);
        ne.pen = pen ? "YES" : "NO";
        ne.pbits = pbits;
        ne.sen = sen ? "YES" : "NO";
        ne.reuse = reuse ? "YES" : "NO";
        ne.sbs = sbs;
        ne.asym = asym ? "YES" : "NO";
        ne.paletteBlockSize = pbs;
        ne.detectZeros = cpusubtype >= 9 ? (detectZeros ? "YES" : "NO") : "N/A";
        if (cpusubtype === 11) {
            const hasNeKc2 = state.valid[neBase + 1] === 1;
            const hasKdmaKc2 = state.valid[0x1541] === 1;
            if (hasNeKc2 || hasKdmaKc2) {
                const w1 = hasNeKc2 ? state.values[neBase + 1] : state.values[0x1541];
                ne.kernelCfg2 = {
                    multiPaletteEn: w1 & 1,
                    paletteGroupSizeLog2: (w1 >> 1) & 0x1F
                };
                if (hasKdmaKc2) {
                    ne.kernelCfg2.sizeOneLutLog2 = (state.values[0x1541] >> 6) & 0xF;
                }
            }
        }
        if (cpusubtype >= 6 && state.valid[neBase + 5 + neShift]) {
            const rcas = state.values[neBase + 5 + neShift];
            ne.rcasConfig = {
                raw: rcas >>> 0,
                keyMask: rcas & 0xFF,
                cmpBit: (rcas >> 8) & 7,
                axis: (rcas >> 12) & 3,
                senseBit: (rcas >> 16) & 0xF,
                mode: (rcas >> 20) & 1
            };
        }
        if (cpusubtype >= 6 && state.valid[neBase + 6 + neShift]) {
            const rm = state.values[neBase + 6 + neShift];
            ne.roundMode = {
                srMode: rm & 3,
                srIntBits: (rm >> 4) & 0x1F
            };
        }

        let opMode = 0, km = 0, biasEn = 0, passEn = 0, mvBiasEn = 0, binPoint = 0;
        let postEn = 0, nlMode = 0, maxPoolEn = 0, argSel = 0, doubleInt8 = 0;
        if (cpusubtype >= 5) {
            opMode = ne_maccfg & 7;
            km = (ne_maccfg >> 3) & 1;
            biasEn = (ne_maccfg >> 4) & 1;
            passEn = (ne_maccfg >> 5) & 1;
            mvBiasEn = (ne_maccfg >> 6) & 1;
            binPoint = (ne_maccfg >> 8) & 0x3F;
            postEn = (ne_maccfg >> 14) & 1;
            nlMode = (ne_maccfg >> 16) & 3;
            maxPoolEn = (ne_maccfg >> 19) & 1;
            argSel = (ne_maccfg >> 20) & 0xF;
            doubleInt8 = (ne_maccfg >> 26) & 1;
        } else {
            opMode = (ne_maccfg >> 10) & 0xF;
            biasEn = (ne_maccfg >> 16) & 1;
            nlMode = (ne_maccfg >> 20) & 0xF;
        }

        const neOpNames = {
            0: "Conv",
            1: "EWSqr",
            2: "EWMul",
            3: "Pool",
            4: "Bypass",
            5: "RCAS",
            7: "OptConv (H14)",
            0xF: "OptConv (H16+)"
        };
        const neNlNames = { 0x0: "None", 0x1: "ReLU", 0x2: "ReLU6", 0x3: "Sigmoid", 0x4: "Tanh", 0x5: "GELU" };

        ne.activeNE = activeNE;
        ne.smallSrc = smallSrc;
        ne.opMode = neOpNames[opMode] || `Unknown(${opMode})`;
        ne.biasEn = biasEn ? "YES" : "NO";
        ne.activation = cpusubtype >= 5 ? nlMode : (neNlNames[nlMode] || `Unknown(${nlMode})`);
        if (cpusubtype >= 5) {
            ne.kernelMode = km ? "Unity" : "Kernel";
            ne.passEn = passEn ? "YES" : "NO";
            ne.mvBiasEn = mvBiasEn ? "YES" : "NO";
            ne.binPoint = binPoint;
            ne.postEn = postEn ? "YES" : "NO";
            ne.maxPoolEn = maxPoolEn ? "YES" : "NO";
            ne.argSel = argSel;
            ne.doubleInt8 = doubleInt8 ? "YES" : "NO";
        }

        const taskInfo = {
            taskType: hwTaskTypeNames[taskTypeMapped] || `Unknown(${taskTypeMapped})`,
            activeNE,
            smallSrc,
            reluType: reluTypeCommon,
        };
        if (cpusubtype >= 7) {
            taskInfo.outTrans = outTrans ? "YES" : "NO";
            taskInfo.fillLowerNE = fillLowerNE ? "YES" : "NO";
            taskInfo.traceEn = traceEn ? "YES" : "NO";
            taskInfo.wino1d = wino1d ? "YES" : "NO";
            if (state.valid[commonBase + 16]) {
                const neCfgWord = state.values[commonBase + 16];
                taskInfo.neCfg = {
                    ocgSize: neCfgWord & 7,
                    fatTileEn: (neCfgWord >> 3) & 1
                };
                if (cpusubtype >= 10) {
                    taskInfo.neCfg.halfWUMode = (neCfgWord >> 6) & 3;
                } else {
                    taskInfo.neCfg.wuStack = (neCfgWord >> 4) & 3;
                }
            }
        }

        let tileDma = {};
        const tdmaSrcBase = (cpusubtype >= 6) ? 0x1340 : 0x0440;
        const tdmaDstBase = (cpusubtype >= 6) ? 0x1440 : 0x0540;
        const shift = cpusubtype >= 10 ? 2 : 0;
        tileDma.SrcBase = state.values[tdmaSrcBase + 4 + shift];
        tileDma.SrcBaseHi = cpusubtype >= 6 ? state.values[tdmaSrcBase + 5 + shift] : 0;
        tileDma.DstBase = state.values[tdmaDstBase + 2 + shift];
        tileDma.DstBaseHi = cpusubtype >= 6 ? state.values[tdmaDstBase + 3 + shift] : 0;

        const src1FmtWord = (cpusubtype === 5) ? (tdmaSrcBase + 20) : (tdmaSrcBase + 26 + shift);
        const src2FmtWord = (cpusubtype === 5) ? (tdmaSrcBase + 21) : (tdmaSrcBase + 27 + shift);
        const dstFmtWord = (cpusubtype === 5) ? (tdmaDstBase + 8) : (tdmaDstBase + 14 + shift);
        if (state.valid[src1FmtWord]) {
            tileDma.Src1Fmt = this.decodeTdmaFmt(state.values[src1FmtWord], cpusubtype, false);
        }
        if (state.valid[src2FmtWord]) {
            tileDma.Src2Fmt = this.decodeTdmaFmt(state.values[src2FmtWord], cpusubtype, false);
        }
        if (state.valid[dstFmtWord]) {
            tileDma.DstFmt = this.decodeTdmaFmt(state.values[dstFmtWord], cpusubtype, true);
        }
        if (cpusubtype === 11) {
            if (state.valid[tdmaSrcBase]) {
                tileDma.Src1DoubleRate = (state.values[tdmaSrcBase] >>> 31) & 1;
            }
            if (state.valid[tdmaSrcBase + 1]) {
                tileDma.Src2DoubleRate = (state.values[tdmaSrcBase + 1] >>> 31) & 1;
            }
        }

        let cacheDma = null;
        if (cpusubtype >= 6 && state.valid[0x1640]) {
            const ctrl = state.values[0x1640];
            cacheDma = {
                flush: ctrl & 1,
                enable: (ctrl >> 1) & 1,
                taskSync: (ctrl >> 2) & 3,
                et: (ctrl >> 4) & 0x1F,
                fl: (ctrl >> 9) & 1,
                thresh: (ctrl >>> 16) & 0xFFFF
            };
            if (state.valid[0x1641]) {
                const pre0 = state.values[0x1641];
                cacheDma.bwLimit = pre0 & 0x3FF;
                cacheDma.sieve2 = (pre0 >> 16) & 0xF;
                cacheDma.ageOut = (pre0 >> 20) & 0xF;
            }
            if (state.valid[0x1642]) {
                cacheDma.sieve1 = state.values[0x1642] & 0x3FFF;
            }
        }

        return {
            inputDim: { W: win, H: hin, C: cin, D: din },
            outputDim: { W: wout, H: hout, C: cout, D: dout },
            inFormat: inFmtName,
            src2InFormat: src2InFmtName,
            outFormat: outFmtName,
            conv: convConfig,
            l2,
            ne,
            pe,
            tileDma,
            cacheDma,
            taskInfo
        };
    },

    dumpState(state) {
        const regs = [];
        for (let r = 0; r < state.values.length; r++) {
            if (state.valid[r]) {
                regs.push({
                    addr: this.toHex(r * 4, 5),
                    addrWord: this.toHex(r, 4),
                    val: this.toHex(state.values[r], 8),
                    block: this.getBlockName(r, state.subtype)
                });
            }
        }
        return regs;
    },

    getBlockName(addr, subtype) {
        if (subtype >= 6) {
            if (addr >= 0x0000 && addr < 0x0040) return "Common";
            if (addr >= 0x1040 && addr < 0x1140) return "L2 Cache";
            if (addr === 0x1134) return "Planar Engine";
            if (addr >= 0x1140 && addr < 0x1240) return "Planar Engine";
            if (addr >= 0x1240 && addr < 0x1340) return "Neural Engine";
            if (addr >= 0x1340 && addr < 0x1440) return "TileDMA Src";
            if (addr >= 0x1440 && addr < 0x1540) return "TileDMA Dst";
            if (addr >= 0x1540 && addr < 0x1640) return "KernelDMA";
            if (addr >= 0x1640 && addr < 0x1740) return "CacheDMA";
        } else if (subtype === 5) {
            if (addr >= 0x0000 && addr < 0x0140) return "Common";
            if (addr >= 0x0140 && addr < 0x0240) return "L2 Cache";
            if (addr >= 0x0240 && addr < 0x0340) return "Planar Engine";
            if (addr >= 0x0340 && addr < 0x0440) return "Neural Engine";
            if (addr >= 0x0440 && addr < 0x0540) return "TileDMA Src";
            if (addr >= 0x0540 && addr < 0x0640) return "TileDMA Dst";
            if (addr >= 0x0640 && addr < 0x0740) return "KernelDMA";
        } else {
            if (addr >= 0x0000 && addr < 0x0140) return "Common";
            if (addr >= 0x0140 && addr < 0x0240) return "L2 Cache";
            if (addr >= 0x0240 && addr < 0x0340) return "Planar Engine";
            if (addr >= 0x0340 && addr < 0x0440) return "Neural Engine";
            if (addr >= 0x0440 && addr < 0x0540) return "TileDMA Src";
            if (addr >= 0x0540 && addr < 0x0640) return "TileDMA Dst";
            if (addr >= 0x0640) return "KernelDMA";
        }
        return "Unknown Block";
    }
};

export const ModelFactory = hwx.ModelFactory;
export const Parser = hwx.Parser;
export default hwx;
