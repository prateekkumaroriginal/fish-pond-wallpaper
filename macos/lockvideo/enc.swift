// enc <in.mov, 3840x2160 60 fps> <out.mov> <temporal layers> <b|p>
// Re-encodes as 240 fps (each frame four times) HEVC Main 10, video range, BT.709, with temporal layers
// ("5 b": five layers, frame reordering on), the way Apple's aerials are made. The layers are what puts the
// tscl/tsas sample groups (sgpd and csgm atoms) in the file; without them the lock screen stays black.
import AVFoundation
import VideoToolbox
let a = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: a[1]))
let track = asset.tracks(withMediaType: .video)[0]
let reader = try! AVAssetReader(asset: asset)
let color: [String: Any] = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
    AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]
let rout = AVAssetReaderTrackOutput(track: track, outputSettings: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, AVVideoColorPropertiesKey: color])
reader.add(rout); reader.startReading()
try? FileManager.default.removeItem(atPath: a[2])
let writer = try! AVAssetWriter(outputURL: URL(fileURLWithPath: a[2]), fileType: .mov)
let win = AVAssetWriterInput(mediaType: .video, outputSettings: nil)
win.expectsMediaDataInRealTime = false
win.mediaTimeScale = 240000
writer.add(win); writer.movieTimeScale = 600

var session: VTCompressionSession!
VTCompressionSessionCreate(allocator: nil, width: 3840, height: 2160, codecType: kCMVideoCodecType_HEVC, encoderSpecification: nil,
    imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &session)
func set(_ k: CFString, _ v: Any) { let s = VTSessionSetProperty(session, key: k, value: v as CFTypeRef); if s != 0 { print("prop", k, s) } }
set(kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_HEVC_Main10_AutoLevel)
set(kVTCompressionPropertyKey_AverageBitRate, 12_000_000)
set(kVTCompressionPropertyKey_ExpectedFrameRate, 240)
set(kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, 1.0)
set(kVTCompressionPropertyKey_RealTime, false)
set(kVTCompressionPropertyKey_AllowFrameReordering, a[4] == "b")
set("NumberOfTemporalLayers" as CFString, Int(a[3])!)
set("BaseLayerFrameRate" as CFString, 240 >> (Int(a[3])! - 1))
set(kVTCompressionPropertyKey_ColorPrimaries, kCVImageBufferColorPrimaries_ITU_R_709_2)
set(kVTCompressionPropertyKey_TransferFunction, kCVImageBufferTransferFunction_ITU_R_709_2)
set(kVTCompressionPropertyKey_YCbCrMatrix, kCVImageBufferYCbCrMatrix_ITU_R_709_2)
VTCompressionSessionPrepareToEncodeFrames(session)

var started = false, failed = false, out: Int64 = 0
let lock = NSLock()
func emit(_ status: OSStatus, _ sb: CMSampleBuffer?) {
    guard status == 0, let sb = sb else { print("encode status", status); failed = true; return }
    lock.lock(); defer { lock.unlock() }
    if !started {
        started = true
        guard writer.startWriting() else { print("start failed", writer.error as Any); exit(1) }
        writer.startSession(atSourceTime: .zero)
    }
    while !win.isReadyForMoreMediaData { usleep(1000) }
    if !win.append(sb) { print("append failed", writer.error as Any); exit(1) }
    out += 1
}
var n: Int64 = 0
while let sb = rout.copyNextSampleBuffer(), let pb = CMSampleBufferGetImageBuffer(sb) {
    for _ in 0..<4 {
        VTCompressionSessionEncodeFrame(session, imageBuffer: pb, presentationTimeStamp: CMTime(value: n * 1000, timescale: 240000),
            duration: CMTime(value: 1000, timescale: 240000), frameProperties: nil, infoFlagsOut: nil) { st, _, s in emit(st, s) }
        n += 1
    }
}
VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
win.markAsFinished()
let sem = DispatchSemaphore(value: 0)
writer.finishWriting { sem.signal() }; sem.wait()
print("frames in", n, "out", out, writer.status == .completed ? "ok" : "\(writer.error as Any)")
