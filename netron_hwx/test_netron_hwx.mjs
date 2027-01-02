import * as fs from 'fs';
import * as hwx from './hwx.js';

class MockStream {
    constructor(buffer) {
        this._buffer = buffer;
        this._position = 0;
    }
    get length() {
        return this._buffer.length;
    }
    get position() {
        return this._position;
    }
    seek(pos) {
        this._position = pos;
    }
    peek(length) {
        if (length === undefined) return this._buffer;
        return this._buffer.subarray(this._position, this._position + length);
    }
    read(length) {
        const end = length === undefined ? this._buffer.length : this._position + length;
        const res = this._buffer.subarray(this._position, end);
        this._position = end;
        return res;
    }
}

class MockContext {
    constructor(filePath) {
        this.identifier = filePath;
        const buf = fs.readFileSync(filePath);
        this.stream = new MockStream(new Uint8Array(buf.buffer, buf.byteOffset, buf.byteLength));
    }
}

async function testFile(path) {
    console.log(`\n================ Testing: ${path} ================`);
    const context = new MockContext(path);
    const factory = new hwx.ModelFactory();

    const matchResult = await factory.match(context);
    console.log(`Match result: '${matchResult}' (expected 'hwx')`);
    if (!matchResult) {
        throw new Error(`Failed to match ${path}`);
    }

    const model = await factory.open(context);
    console.log(`Model Format: ${model.format}`);
    console.log(`Model Producer: ${model.producer}`);
    console.log(`Model Version: ${model.version}`);
    console.log(`Model Description: ${model.description}`);
    console.log(`Metadata:`, model.metadata.map(m => `${m.name}=${m.value}`));

    console.log(`Model Modules: ${model.modules.length}`);
    for (let mIdx = 0; mIdx < model.modules.length; mIdx++) {
        const g = model.modules[mIdx];
        console.log(`  Module [${mIdx}]: ${g.name} (${g.nodes.length} nodes, ${g.inputs.length} inputs, ${g.outputs.length} outputs)`);
    }

    const graph = model.modules[0];
    console.log(`Active Graph Name: ${graph.name}`);
    console.log(`Graph Inputs: ${graph.inputs.length}`);
    graph.inputs.forEach(i => console.log(`  Input: ${i.name} -> ${i.value[0].name} ${i.value[0].type}`));
    console.log(`Graph Outputs: ${graph.outputs.length}`);
    graph.outputs.slice(0, 3).forEach(o => console.log(`  Output: ${o.name} -> ${o.value[0].name} ${o.value[0].type}`));
    console.log(`Graph Total Nodes: ${graph.nodes.length}`);

    // Print first 5 nodes
    console.log(`\nSample Nodes (first 5):`);
    for (let i = 0; i < Math.min(5, graph.nodes.length); i++) {
        const n = graph.nodes[i];
        const inStr = n.inputs.map(a => `${a.name}: ${a.value.map(v => v.name).join(',')}`).join('; ');
        const outStr = n.outputs.map(a => `${a.name}: ${a.value.map(v => v.name).join(',')}`).join('; ');
        console.log(`  [Node ${i}] ${n.name} | Type: ${n.type.name} (${n.type.category})`);
        console.log(`    Inputs:  ${inStr}`);
        console.log(`    Outputs: ${outStr}`);
        const attrKeys = n.attributes.map(a => a.name).join(', ');
        console.log(`    Attributes: ${attrKeys}`);
    }

    // Check for residual add nodes
    const residualNodes = graph.nodes.filter(n => n.inputs.length > 1);
    console.log(`\nNodes with multiple inputs (e.g. residual joins): ${residualNodes.length}`);
    for (const n of residualNodes.slice(0, 5)) {
        const inStr = n.inputs.map(a => `${a.name}: ${a.value.map(v => v.name).join(',')}`).join('; ');
        console.log(`  ${n.name} [${n.type.name}]: ${inStr}`);
    }

    console.log(`[PASS] ${path}`);
}

function denseInsn(wordAddr, values) {
    const hdr = (wordAddr & 0x7FFF) | (((values.length - 1) & 0x3F) << 15);
    return [hdr, ...values];
}

function makeDenseTask(tid, subtype, wordsStream, { exeCycles = 10, liveOuts = 0, ctrlFlags = 0, dtid = null } = {}) {
    const tde = (ctrlFlags >> 1) & 1;
    const hdrWords = (subtype === 5 || subtype === 6)
        ? [0, exeCycles & 0xFFFF, 0, 0, 0, 0, liveOuts >>> 0, ctrlFlags >>> 0]
        : [0, exeCycles & 0xFFFF, 0, 0, 0, 0, 0, liveOuts >>> 0, ctrlFlags >>> 0];
    if (tde) {
        if (dtid === null || dtid === undefined) throw new Error('TDE=1 requires dtid');
        hdrWords.push(dtid & 0xFFFF);
    }
    const allWords = [...hdrWords, ...wordsStream];
    const taskSize = allWords.length;
    allWords[0] = (tid & 0xFFFF) | ((taskSize & 0x7FF) << 16);
    const alignedLen = Math.ceil((taskSize * 4) / 16) * 16;
    const buf = new Uint8Array(alignedLen);
    const view = new DataView(buf.buffer);
    for (let i = 0; i < taskSize; i++) {
        view.setUint32(i * 4, allWords[i] >>> 0, true);
    }
    return buf;
}

function buildMachoHwx(subtype, tasksBytes) {
    const textBodyLen = 16 + tasksBytes.reduce((s, b) => s + b.length, 0);
    const textOffset = 4096;
    const total = new Uint8Array(textOffset + textBodyLen);
    const view = new DataView(total.buffer);
    // mach_header_64
    view.setUint32(0, 0xBEEFFACE, true);
    view.setUint32(4, 0x00000080, true);
    view.setUint32(8, subtype, true);
    view.setUint32(12, 2, true);
    view.setUint32(16, 1, true);
    view.setUint32(20, 72 + 80, true);
    // LC_SEGMENT_64 __TEXT
    const segOff = 32;
    view.setUint32(segOff + 0, 0x19, true);
    view.setUint32(segOff + 4, 72 + 80, true);
    '__TEXT'.split('').forEach((c, idx) => total[segOff + 8 + idx] = c.charCodeAt(0));
    view.setBigUint64(segOff + 32, BigInt(textBodyLen), true);
    view.setBigUint64(segOff + 40, BigInt(textOffset), true);
    view.setBigUint64(segOff + 48, BigInt(textBodyLen), true);
    view.setUint32(segOff + 56, 5, true);
    view.setUint32(segOff + 60, 5, true);
    view.setUint32(segOff + 64, 1, true);
    // section_64 __text
    const sectOff = segOff + 72;
    '__text'.split('').forEach((c, idx) => total[sectOff + idx] = c.charCodeAt(0));
    '__TEXT'.split('').forEach((c, idx) => total[sectOff + 16 + idx] = c.charCodeAt(0));
    view.setBigUint64(sectOff + 40, BigInt(textBodyLen), true);
    view.setUint32(sectOff + 48, textOffset, true);
    view.setUint32(sectOff + 52, 4, true);

    let pos = textOffset + 16;
    for (const tb of tasksBytes) {
        total.set(tb, pos);
        pos += tb.length;
    }
    return total;
}

function getAttr(node, name) {
    const a = node.attributes.find(x => x.name === name);
    return a ? a.value : undefined;
}

function assert(cond, msg) {
    if (!cond) throw new Error(`Assertion failed: ${msg}`);
}

async function testSynthetic() {
    const factory = new hwx.ModelFactory();
    const openBuf = async (name, bytes) => {
        const ctx = { identifier: name, stream: new MockStream(bytes) };
        assert(await factory.match(ctx) === 'hwx', `match ${name}`);
        return factory.open(ctx);
    };

    // 1. Synthetic H14 (subtype=5) with TDE=0 and TDE=1
    const h14s0 = denseInsn(0x0000, [32 | (16 << 16), 0, 0x2A, 8, 16, 32 | (16 << 16), 0, 0, 0]);
    const h14t0 = makeDenseTask(1, 5, h14s0, { liveOuts: 0x00000003, ctrlFlags: 1 | (1 << 16) });
    const h14s1 = denseInsn(0x0000, [16 | (8 << 16), 0, 0x2A, 16, 32, 16 | (8 << 16), 0, 0, 0]);
    const h14t1 = makeDenseTask(2, 5, h14s1, { liveOuts: 0x00000001, ctrlFlags: 1 | (1 << 1) | (1 << 16), dtid: 0x0007 });
    const m14 = await openBuf('synthetic_h14.hwx', buildMachoHwx(5, [h14t0, h14t1]));
    const g14 = m14.modules[0];
    assert(g14.nodes.length === 2, `h14 nodes=${g14.nodes.length}`);
    assert(JSON.stringify(g14.nodes[0].outputs[0].value[0].type.shape.dimensions) === '[1,16,16,32]', 'h14 t0 out shape');
    assert(getAttr(g14.nodes[0], 'header_live_outs') === '0x00000003', 'h14 t0 live_outs');
    assert(getAttr(g14.nodes[0], 'header_ene') === 1, 'h14 t0 ene');
    assert(getAttr(g14.nodes[1], 'header_tde') === 1, 'h14 t1 tde');
    assert(getAttr(g14.nodes[1], 'header_dtid') === '0x0007', 'h14 t1 dtid');
    assert(JSON.stringify(g14.nodes[1].outputs[0].value[0].type.shape.dimensions) === '[1,32,8,16]', 'h14 t1 out shape');
    console.log('[PASS] synthetic H14 (TDE=0 & TDE=1)');

    // 2. Synthetic H18 (subtype=10): E4M3, HalfWUMode=1, PalBlkSz=2, PE Scale=16.0, DstFmt ZeroPad
    const chCfgH18 = 4 | (2 << 3) | (4 << 6); // In=E4M3, Src2=FLOAT16, Out=E4M3
    const neCfgH18 = 1 << 6;                  // HalfWUMode=1
    const h18Stream = [
        ...denseInsn(0x0000, [chCfgH18, 64, 64, 64, 0, 64, 64, 64, 0, 1]),
        ...denseInsn(0x0010, [neCfgH18]),
        ...denseInsn(0x1142, [0x41800000]), // PE_Scale = 16.0 (FP32)
        ...denseInsn(0x1240, [3 | (2 << 25) | (1 << 28), 0]), // KernelCfg: E4M3, PalBlkSz=2, DetectZeros=1
        ...denseInsn(0x1340 + 28, [1 | (4 << 8) | (1 << 24)]), // Src1Fmt E4M3 Saturate
        ...denseInsn(0x1440 + 16, [1 | (4 << 8) | (1 << 29) | (1 << 28) | (1 << 31)]), // DstFmt ZeroPad(F=1,L=1,Left=0,Right=1)
    ];
    const m18 = await openBuf('synthetic_h18.hwx', buildMachoHwx(10, [makeDenseTask(0, 10, h18Stream, { ctrlFlags: 1 })]));
    const n18 = m18.modules[0].nodes[0];
    assert(getAttr(n18, 'in_format') === 'E4M3', 'h18 in_format');
    assert(getAttr(n18, 'src2_in_format') === 'FLOAT16', 'h18 src2_in_format');
    assert(getAttr(n18, 'out_format') === 'E4M3', 'h18 out_format');
    assert(getAttr(n18, 'half_wu_mode') === 1, 'h18 half_wu_mode');
    assert(getAttr(n18, 'ne_palette_block_size') === 2, 'h18 pal_blk_sz');
    assert(getAttr(n18, 'pe_scale') === 16, 'h18 pe_scale');
    assert(getAttr(n18, 'tdma_src1_fmt').includes('Saturate'), 'h18 src1_fmt');
    assert(getAttr(n18, 'tdma_dst_fmt').includes('ZeroPad(F=1,L=1,Left=0,Right=1)'), 'h18 dst_fmt');
    assert(!getAttr(n18, 'registers').some(r => r.startsWith('Unknown Block')), 'h18 no unknown blocks');
    console.log('[PASS] synthetic H18 (E4M3, HalfWUMode, PalBlkSz, PE Scale, ZeroPad)');

    // 3. Synthetic H19 (subtype=11): Publish, PrefetchDMA, LiveOuts, KernelCfg2, FIFOMode, DoubleRate, TDE=1 DTID
    const h19s0 = [
        ...denseInsn(0x0000, [0x22, 16, 1, 128, 0, 16, 1, 64, 0, 1]),
        ...denseInsn(0x1041, [(1 << 27) | (1 << 31)]), // L2_Src1Cfg: FIFOMode=1 DoubleRate=1
        ...denseInsn(0x1241, [1 | (4 << 1)]),          // NE KernelCfg2
        ...denseInsn(0x1340, [1 | (1 << 31)]),         // Src1DMAConfig DoubleRate=1
        ...denseInsn(0x1541, [1 | (4 << 1) | (2 << 6)]), // KDMA KernelCfg2
    ];
    const h19t0 = makeDenseTask(1, 11, h19s0, { liveOuts: 5, ctrlFlags: 1 | (1 << 3) | (1 << 6) | (1 << 16) });
    const h19s1 = denseInsn(0x0000, [0x22, 128, 1, 64, 0, 128, 1, 64, 0, 1]);
    const h19t1 = makeDenseTask(2, 11, h19s1, { ctrlFlags: 1 | (1 << 1) | (1 << 4) | (1 << 5) | (1 << 16), dtid: 0x0013 });
    const m19 = await openBuf('synthetic_h19.hwx', buildMachoHwx(11, [h19t0, h19t1]));
    const g19 = m19.modules[0];
    const m19StreamMeta = m19.metadata.find(x => x.name === 'stream_count');
    assert(m19StreamMeta && m19StreamMeta.value === 1, 'h19 stream_count=1');
    assert(getAttr(g19.nodes[0], 'header_publish') === 1, 'h19 t0 publish');
    assert(getAttr(g19.nodes[0], 'header_prefetch_dma') === 1, 'h19 t0 prefetch_dma');
    assert(getAttr(g19.nodes[0], 'header_live_outs') === '0x00000005', 'h19 t0 live_outs');
    assert(getAttr(g19.nodes[0], 'ne_kernel_cfg2') === 'MultiPal=1 PalGroupLog2=4 SizeOneLutLog2=2', 'h19 t0 kernel_cfg2');
    assert(getAttr(g19.nodes[0], 'l2_mode_flags') === 'Src1:FIFOMode=1 Src1:DoubleRate=1', 'h19 t0 l2_mode_flags');
    assert(getAttr(g19.nodes[0], 'tdma_double_rate') === 'Src1=1', 'h19 t0 tdma_double_rate');
    assert(getAttr(g19.nodes[1], 'header_tde') === 1, 'h19 t1 tde');
    assert(getAttr(g19.nodes[1], 'header_ldtid_rdtid') === 1, 'h19 t1 ldtid_rdtid');
    assert(getAttr(g19.nodes[1], 'header_dtid') === '0x0013', 'h19 t1 dtid');
    console.log('[PASS] synthetic H19 (Publish, KernelCfg2, FIFOMode, DoubleRate, TDE=1 DTID)');

    // 4. Synthetic multi-stream H19 (bonded dual-stream): Stream 0 (TID 1->2) + Stream 1 (TID 1->2)
    const msS0t0 = makeDenseTask(1, 11, denseInsn(0x0000, [0x22, 16, 1, 64, 0, 16, 1, 64, 0, 1]), { ctrlFlags: 1 | (1 << 6) | (1 << 16) });
    const msS0t1 = makeDenseTask(2, 11, denseInsn(0x0000, [0x22, 16, 1, 64, 0, 8, 1, 64, 0, 1]), { ctrlFlags: 1 | (1 << 16) });
    const msS1t0 = makeDenseTask(1, 11, denseInsn(0x0000, [0x22, 32, 1, 64, 0, 32, 1, 64, 0, 1]), { ctrlFlags: 1 | (1 << 1) | (1 << 16), dtid: 0x0002 });
    const msS1t1 = makeDenseTask(2, 11, denseInsn(0x0000, [0x22, 32, 1, 64, 0, 16, 1, 64, 0, 1]), { ctrlFlags: 1 | (1 << 16) });
    const m19Multi = await openBuf('synthetic_h19_multistream.hwx', buildMachoHwx(11, [msS0t0, msS0t1, msS1t0, msS1t1]));
    const multiMeta = m19Multi.metadata.find(x => x.name === 'stream_count');
    assert(multiMeta && multiMeta.value === 2, 'multi stream_count=2');
    assert(m19Multi.modules.length === 2, `multi modules=${m19Multi.modules.length}`);
    assert(m19Multi.modules[0].name === 'Stream 0 (2 tasks)', `m0 name=${m19Multi.modules[0].name}`);
    assert(m19Multi.modules[1].name === 'Stream 1 (2 tasks)', `m1 name=${m19Multi.modules[1].name}`);
    assert(m19Multi.modules[0].nodes.length === 2 && m19Multi.modules[1].nodes.length === 2, 'multi per-stream node counts');
    assert(getAttr(m19Multi.modules[0].nodes[0], 'stream_index') === 0, 's0 n0 stream_index=0');
    assert(getAttr(m19Multi.modules[0].nodes[1], 'task_index') === 1, 's0 n1 task_index=1');
    assert(getAttr(m19Multi.modules[0].nodes[0], 'header_publish') === 1, 's0 n0 header_publish=1');
    assert(getAttr(m19Multi.modules[1].nodes[0], 'stream_index') === 1, 's1 n0 stream_index=1');
    assert(getAttr(m19Multi.modules[1].nodes[0], 'task_index') === 2, 's1 n0 task_index=2');
    assert(getAttr(m19Multi.modules[1].nodes[1], 'task_index') === 3, 's1 n1 task_index=3');
    assert(getAttr(m19Multi.modules[1].nodes[0], 'header_tde') === 1, 's1 n0 header_tde=1');
    assert(getAttr(m19Multi.modules[1].nodes[0], 'header_dtid') === '0x0002', 's1 n0 header_dtid=0x0002');
    console.log('[PASS] synthetic multi-stream H19 (2 streams, per-stream modules & attributes)');
}

async function main() {
    await testSynthetic();

    const testFiles = [
        "./pytorch_fp8_conv.mlmodelc/model.hwx",
        "./resnet50_fp16_m4/864A55188C0CF96F9B8AC6F768721ED331239D2D6235C0F9C02D14C9EF047E1F/model.hwx",
        "./resnet50_fp16_m1/AAC1287057A13DC504B2251BDDEF86F895F48BBAC83698A3787D82844AC839DB/model.hwx",
        "./mobilenet_v2_quant_m4/899CA02D20D18C103C787B716A05AAACB2D76CFE0AA0F502D237A47487EC72F8/model.hwx",
        "/System/Library/PrivateFrameworks/VideoProcessing.framework/Versions/A/Resources/cnn_frame_enhancer_192p.H16.espresso.hwx",
        "/System/Library/PrivateFrameworks/VideoProcessing.framework/Versions/A/Resources/cnn_frame_enhancer_192p.H17.espresso.hwx"
    ];

    for (const f of testFiles) {
        if (fs.existsSync(f)) {
            await testFile(f);
        }
    }
}

main().catch(err => {
    console.error("Test failed:", err);
    process.exit(1);
});
