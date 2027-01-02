#!/usr/bin/env python3
"""The frame's `!`, kernel by kernel, on the GPU's own clock: patch the Metal driver in a program's emitted C, build it,
and sum what it says.

    bend --relaxed-math test/tour.bend -o build/tour.c
    python3 test/trace.py build/tour.c                               # builds build/tour_trace
    BEND_TRACE=kernels build/tour_trace 735 462 time 6 16 $(python3 test/tour.py words limit) 2> t.txt  # a line a `!` (or BEND_TRACE=turns)
    python3 test/trace.py sum t.txt 22 6                             # means by 22 lines, the first 6 left out

A `!` runs in turns, a command buffer each, three sent ahead: grow1 (one group of 128 lanes forks the root till each
of 128 rings holds a task), grow (each group does the same with its own), full (a turn that starts with a task a
lane), run (each lane runs its task to the end) and pack (the freed pages, and the next turn's count). `kernels` puts
each in an encoder of its own, between two of the GPU's timestamps, which makes the `!` a little longer; `turns`
leaves the driver as it is and reads the buffers' own clocks: `first` from the `!`'s start on the host to the GPU's,
`t1`, `t2`.. each turn, `gaps` between them, `spare` the turns sent ahead for nothing, `last` from the last turn's
end to the host's. Milliseconds. It reaches into the runtime's text (Bend 2.0.40), so a new Bend may need KEEP."""
import re, statistics as st, subprocess, sys

HEAD = 'static void gpu_pass(u64* H) {\n  id<MTLCommandBuffer> cb[GPU_DEEP] = { nil };\n'
KEEP = '''        gpu_enc = [c computeCommandEncoder];
        [gpu_enc setComputePipelineState:gpu_pso];
        [gpu_enc setBuffer:gpu_buf offset:0 atIndex:0];
        [gpu_enc setThreadgroupMemoryLength:TG_HOLD * 8 atIndex:0];
        gpu_run();
        [gpu_enc endEncoding];
'''
MORE = '''
#define TR_MOST 32
static int tr_on = -1;
static u32 tr_n;
static bool tr_did[TR_MOST];
static id<MTLCommandBuffer> tr_cb[TR_MOST];
static id<MTLCounterSampleBuffer> tr_buf;
static id<MTLFence> tr_fence;

static double tr_now(void) {
  return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) * 1e-9;
}

static void tr_open(void) {
  const char* s = getenv("BEND_TRACE");
  tr_on = s == NULL ? 0 : s[0] == 'k' ? 2 : 1;
  if (tr_on == 2) {
    MTLCounterSampleBufferDescriptor* d = [MTLCounterSampleBufferDescriptor new];
    for (id<MTLCounterSet> x in gpu_dev.counterSets) {
      if ([x.name isEqualToString:MTLCommonCounterSetTimestamp]) {
        d.counterSet = x;
      }
    }
    d.storageMode = MTLStorageModeShared;
    d.sampleCount = TR_MOST * 10;
    tr_buf = [gpu_dev newCounterSampleBufferWithDescriptor:d error:nil];
    tr_fence = [gpu_dev newFence];
  }
}

static void tr_run(id<MTLCommandBuffer> c, u32 at) {
  for (u32 i = 0; i < 5; i += 1) {
    MTLComputePassDescriptor* p = [MTLComputePassDescriptor computePassDescriptor];
    p.sampleBufferAttachments[0].sampleBuffer = tr_buf;
    p.sampleBufferAttachments[0].startOfEncoderSampleIndex = at * 10 + i * 2;
    p.sampleBufferAttachments[0].endOfEncoderSampleIndex = at * 10 + i * 2 + 1;
    gpu_enc = [c computeCommandEncoderWithDescriptor:p];
    [gpu_enc waitForFence:tr_fence];
    [gpu_enc setComputePipelineState:gpu_pso];
    [gpu_enc setBuffer:gpu_buf offset:0 atIndex:0];
    [gpu_enc setThreadgroupMemoryLength:TG_HOLD * 8 atIndex:0];
    gpu_kernel((u32[]){ 0, 0, 1, 3, 2 }[i], i);
    [gpu_enc updateFence:tr_fence];
    [gpu_enc endEncoding];
  }
}

static void tr_say(double from, double to) {
  static const char* name[] = { "grow1", "grow", "full", "run", "pack" };
  double end = from;
  NSMutableString* s = [NSMutableString stringWithFormat:@"trace wall %.4f", (to - from) * 1e3];
  for (u32 i = 0; i < tr_n; i += 1) {
    double a = [tr_cb[i] GPUStartTime], b = [tr_cb[i] GPUEndTime];
    if (tr_on == 1) {
      [s appendFormat:@" gap%u %.4f t%u %.4f", i + 1, (a - end) * 1e3, i + 1, (b - a) * 1e3];
    } else {
      NSData* d = [tr_buf resolveCounterRange:NSMakeRange(i * 10, 10)];
      const MTLCounterResultTimestamp* t = d.bytes;
      for (u32 k = 0; k < 5; k += 1) {
        [s appendFormat:@" %s.%u %.4f", name[k], i + 1, (t[k * 2 + 1].timestamp - t[k * 2].timestamp) * 1e-6];
      }
      [s appendFormat:@" t%u %.4f", i + 1, (b - a) * 1e3];
    }
    end = b;
    tr_cb[i] = nil;
  }
  fprintf(stderr, "%s last %.4f\\n", s.UTF8String, (to - end) * 1e3);
}

'''

def build(src):
    s = open(src).read()
    for old in (HEAD, KEEP):
        if s.count(old) != 1:
            sys.exit("the runtime's text changed: a snippet was not found once in " + src)
    s = s.replace(HEAD, MORE + 'static void gpu_turns(u64* H) {\n  id<MTLCommandBuffer> cb[GPU_DEEP] = { nil };\n')
    s = s.replace(KEEP, '        if (tr_on != 0) {\n          tr_cb[tr_n] = c;\n        }\n        if (tr_on == 2) {\n          tr_run(c, tr_n++);\n        } else {\n          tr_n += tr_on;\n'
                  + KEEP.replace('\n        ', '\n          ').replace('        gpu_enc =', '          gpu_enc =') + '        }\n')
    at = s.index('#elif BEND_CUDA', s.index('static void gpu_turns('))
    s = s[:at] + '''static void gpu_pass(u64* H) {
  if (tr_on < 0) {
    tr_open();
  }
  tr_n = 0;
  double from = tr_now();
  gpu_turns(H);
  double to = tr_now();
  if (tr_on != 0) {
    @autoreleasepool {
      tr_say(from, to);
    }
  }
}

''' + s[at:]
    out = src[:-2] + '_trace'
    open(out + '.c', 'w').write(s)
    subprocess.run(['clang', '-DBEND_METAL=1', '-DBEND_RELAXED=1', '-x', 'objective-c', '-fobjc-arc', '-fmodules', '-std=c11', '-O3',
                    out + '.c', '-lpthread', '-lm', '-o', out], check=True)
    subprocess.run([out, '+RTS', '--gpu-build'], check=True)
    print('built', out)

def total(path, per, skip):
    rows = [dict((k, float(v)) for k, v in re.findall(r'(\S+) (-?[\d.]+)', l[6:])) for l in open(path) if l.startswith('trace ')]
    groups = [rows[i:i + per][skip:] for i in range(0, len(rows), per)]
    for k in max(rows, key=len):
        m = [st.mean(r.get(k, 0) for r in g) for g in groups if g]
        if max(map(abs, m)) >= 0.0005:
            print(k.ljust(10), *(f'{x:7.3f}' for x in m), f'  mean {st.mean(m):7.3f}')

if len(sys.argv) == 2 and sys.argv[1].endswith('.c'):
    build(sys.argv[1])
elif len(sys.argv) >= 3 and sys.argv[1] == 'sum':
    total(sys.argv[2], int((sys.argv + ['1000000'])[3]) if len(sys.argv) > 3 else 1000000, int(sys.argv[4]) if len(sys.argv) > 4 else 0)
else:
    sys.exit(__doc__)
