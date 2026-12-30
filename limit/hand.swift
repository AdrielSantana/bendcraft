// The harness of the frame by hand: limit/README says how to run it.
//   hand check  METAL KERNELS [options]                    compiles alone, no frame
//   hand shots  METAL KERNELS IN W H PREFIX [options]      each view's first picture, PREFIX<view>.raw (words)
//   hand time   METAL KERNELS IN W H SKIP N [options]      a line a view: us a frame on the wall and on the GPU
// KERNELS: comma-separated, each name@GX[xGY][/TXxTY]: a dispatch of the frame, a thread for every GX x GY pixels, in
// groups of TX x TY. name+@.. has a line more at the edges, name@0 one thread, name@128 the 128x128 lanes of Bend.
// Options: -D NAME=V          a switch of the program
//          --views a,b        these views alone
//          --safe             no relaxed math
//          --special          function constants by view: 0 rain, 1 torches, 2 night
//          --off, --off-base  bits, looks taken from Cam.fl and Cam.base
//          --pad BYTES        zeros before the world in buffer 0, for Bend's own pixel
//          --hold BYTES       of threadgroup memory a group asks for and leaves, as Bend's runtime does (TG_HOLD)
import Foundation
import Metal

struct Stop: Error { let why: String }
func fail(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(1) }

var args = Array(CommandLine.arguments.dropFirst())
var defs: [String: NSObject] = [:], only: [String] = [], pad = 0, off: UInt32 = 0, offBase: UInt32 = 0, special = false, relaxed = true, hold = 0, plain: [String] = []
while !args.isEmpty {
  let a = args.removeFirst()
  switch a {
  case "-D":
    let p = args.removeFirst().split(separator: "=", maxSplits: 1).map(String.init)
    defs[p[0]] = (p.count > 1 ? p[1] : "1") as NSString
  case "--views": only = args.removeFirst().split(separator: ",").map(String.init)
  case "--pad": pad = Int(args.removeFirst())!; defs["PAD"] = "\(pad)" as NSString
  case "--hold": hold = Int(args.removeFirst())!; defs["HOLD"] = "1" as NSString
  case "--off": off = UInt32(args.removeFirst())!
  case "--off-base": offBase = UInt32(args.removeFirst())!
  case "--special": special = true
  case "--safe": relaxed = false
  default: plain.append(a)
  }
}
guard plain.count >= 3 else { fail("hand check|shots|time METAL KERNELS ...") }
let what = plain[0]
let dev = MTLCreateSystemDefaultDevice()!
let src = try! String(contentsOfFile: plain[1], encoding: .utf8)
let opts = MTLCompileOptions()
opts.mathMode = relaxed ? .relaxed : .safe
opts.preprocessorMacros = defs
let t0 = Date()
let lib: MTLLibrary
do { lib = try dev.makeLibrary(source: src, options: opts) } catch { fail("\(error)".split(separator: "\n").filter { $0.contains("error") }.prefix(20).joined(separator: "\n")) }

struct Pass { let pso: MTLComputePipelineState, gx: Int, gy: Int, more: Int, tg: MTLSize? }
// a kernel's pipeline for what a view holds: whether it is wet, has torches, is lit by the moon
func pass(_ s: String, _ has: [Bool] = [true, true, true]) -> Pass {
  var name = s, gx = 1, gy = 1, more = 0
  var tg: MTLSize? = nil
  if let i = name.firstIndex(of: "/") {
    let t = name[name.index(after: i)...].split(separator: "x").map { Int($0)! }
    tg = MTLSize(width: t[0], height: t.count > 1 ? t[1] : 1, depth: 1)
    name = String(name[..<i])
  }
  if let i = name.firstIndex(of: "@") {
    let t = name[name.index(after: i)...].split(separator: "x").map { Int($0)! }
    gx = t[0]; gy = t.count > 1 ? t[1] : t[0]
    name = String(name[..<i])
  }
  if name.hasSuffix("+") { more = 1; name.removeLast() }
  let fc = MTLFunctionConstantValues()
  for (i, b) in has.enumerated() { var v = b; fc.setConstantValue(&v, type: .bool, index: i) }
  do {
    let f = try lib.makeFunction(name: name, constantValues: fc)
    let p = try dev.makeComputePipelineState(function: f)
    if what == "check" { print("\(name): \(p.maxTotalThreadsPerThreadgroup) threads a group, simd \(p.threadExecutionWidth), \(String(format: "%.1f", Date().timeIntervalSince(t0))) s") }
    return Pass(pso: p, gx: gx, gy: gy, more: more, tg: tg)
  } catch { fail("\(name): \(error)") }
}
var passes = plain[2].split(separator: ",").map { pass(String($0)) }
if what == "check" { exit(0) }

let dir = plain[3], w = Int(plain[4])!, h = Int(plain[5])!
let que = dev.makeCommandQueue()!
let views = ["start", "meadow", "hill", "lake", "rainlake", "torch", "nightlake", "nightsky"]
var cams: [String: [[UInt32]]] = [:]
for l in try! String(contentsOfFile: dir + "/cams.txt", encoding: .utf8).split(separator: "\n") where l.hasPrefix("cam ") {
  let p = l.split(separator: " ")
  var c = p[3...].map { UInt32($0)! }
  c[8] = UInt32(w); c[9] = UInt32(h); c[7] &= ~off; c[5] &= ~offBase
  cams[String(p[1]), default: []].append(c)
}
let out = dev.makeBuffer(length: w * h * 4, options: .storageModeShared)!
let mid = dev.makeBuffer(length: 32 << 20, options: .storageModeShared)!
let lane = dev.makeBuffer(length: 1 << 16, options: .storageModeShared)!

func frame(_ world: MTLBuffer, _ cam: [UInt32]) -> (Double, Double) {
  let a = DispatchTime.now().uptimeNanoseconds
  let cb = que.makeCommandBuffer()!
  let e = cb.makeComputeCommandEncoder()!
  e.setBuffer(world, offset: 0, index: 0)
  e.setBytes(cam, length: 68, index: 1)
  e.setBuffer(out, offset: 0, index: 2)
  e.setBuffer(mid, offset: 0, index: 3)
  memcpy(lane.contents(), cam, 68)
  memset(lane.contents() + 128, 0, 4096)
  e.setBuffer(lane, offset: 0, index: 4)
  if hold > 0 { e.setThreadgroupMemoryLength(hold, index: 0) }
  for p in passes {
    e.setComputePipelineState(p.pso)
    let n = p.pso.maxTotalThreadsPerThreadgroup, sw = p.pso.threadExecutionWidth
    let tg = p.tg ?? MTLSize(width: 8, height: max(1, min(n / 8, sw / 8)), depth: 1)
    let grid = p.gx == 0 ? MTLSize(width: 1, height: 1, depth: 1) : p.gx == 128 ? MTLSize(width: 128, height: 128, depth: 1)
      : MTLSize(width: (w + p.gx - 1) / p.gx + p.more, height: (h + p.gy - 1) / p.gy + p.more, depth: 1)
    e.dispatchThreads(grid, threadsPerThreadgroup: tg)
  }
  e.endEncoding()
  cb.commit()
  cb.waitUntilCompleted()
  let b = DispatchTime.now().uptimeNanoseconds
  if let err = cb.error { fail("the GPU: \(err)") }
  return (Double(b - a) / 1000, (cb.gpuEndTime - cb.gpuStartTime) * 1e6)
}

func hash() -> UInt32 {
  let p = out.contents().bindMemory(to: UInt32.self, capacity: w * h)
  var k: UInt32 = 17
  for i in 0..<(w * h) { k = (k ^ (k >> 15)) &* 2246822519 &+ p[i] }
  return k
}

func load(_ v: String) -> MTLBuffer {
  let d = try! Data(contentsOf: URL(fileURLWithPath: dir + "/" + v + ".world"))
  let b = dev.makeBuffer(length: pad + 16 << 20, options: .storageModeShared)!
  d.withUnsafeBytes { _ = memcpy(b.contents() + pad, $0.baseAddress!, d.count) }
  return b
}

for v in views where only.isEmpty || only.contains(v) {
  let world = load(v), cs = cams[v]!
  if special {
    let c = cs[0], words = world.contents().bindMemory(to: UInt32.self, capacity: 1 << 20)
    let placed = (540672..<606208).contains { words[$0] != 0 }
    passes = plain[2].split(separator: ",").map { pass(String($0), [Float(bitPattern: c[15]) > 0, placed || c[5] >> 26 & 1 == 1, Float(bitPattern: c[11]) < -0.02]) }
  }
  if what == "shots" {
    _ = frame(world, cs[0])
    try! Data(bytes: out.contents(), count: w * h * 4).write(to: URL(fileURLWithPath: plain[6] + v + ".raw"))
    continue
  }
  let skip = Int(plain[6])!, n = Int(plain[7])!
  var wall = 0.0, gpu = 0.0
  for i in 0..<(skip + n) {
    let (a, b) = frame(world, cs[i % cs.count])
    if i >= skip { wall += a; gpu += b }
  }
  print("view \(v) us \(Int(wall / Double(n))) gpu \(Int(gpu / Double(n))) hash \(hash())")
}
