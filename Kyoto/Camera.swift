import AVFoundation
import Combine
import CoreImage
import ImageIO
import UIKit

struct CameraFrame {
    let image: CGImage
    let analysis: FrameAnalysis
    let lights: [TrackedLight]
}

struct Photograph {
    let data: Data
    var record: CaptureRecord
    var differences: [String]
}

final class Camera: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {
    @Published private(set) var frame: CameraFrame?
    @Published private(set) var status = "Opening camera…"
    @Published private(set) var denied = false
    @Published private(set) var ready = false
    @Published private(set) var busy = false
    @Published private(set) var hasOtherCamera = false

    private let queue = DispatchQueue(label: "kyoto.capture", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let video = AVCaptureVideoDataOutput()
    private let photos = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var tracker = LightTracker()
    private var lastFrame = 0.0
    private var active = false
    private var generation = 0
    private var target: CaptureRecord?
    private var notes = [String]()
    private var settingsReady = false
    private var pending: ((Result<Photograph, Error>) -> Void)?
    private var atShutter: CaptureRecord?
    private var pendingPhoto: Result<Photograph, Error>?
    private var requestID: Int64?
    private var interruptionTokens = [NSObjectProtocol]()

    override init() {
        super.init()
        let center = NotificationCenter.default
        for name in [AVCaptureSession.wasInterruptedNotification, AVCaptureSession.interruptionEndedNotification, AVCaptureSession.runtimeErrorNotification] {
            interruptionTokens.append(center.addObserver(forName: name, object: session, queue: nil) { [weak self] note in
                guard let self else { return }
                self.queue.async {
                    guard self.active else { return }
                    if note.name == AVCaptureSession.interruptionEndedNotification {
                        if !self.session.isRunning { self.session.startRunning() }
                        self.postStatus()
                    } else {
                        DispatchQueue.main.async {
                            self.frame = nil
                            self.ready = false
                            self.status = "Camera interrupted. Resume the camera or open the sample."
                        }
                    }
                }
            })
        }
    }

    deinit { for token in interruptionTokens { NotificationCenter.default.removeObserver(token) } }

    func start(front: Bool = false, matching: CaptureRecord? = nil) {
        ready = false
        denied = false
        frame = nil
        status = "Opening camera…"
        queue.async {
            self.generation += 1
            let generation = self.generation
            self.active = true
            func authorized(_ allowed: Bool) {
                self.queue.async {
                    guard self.active, generation == self.generation else { return }
                    if allowed { self.configure(front: front, matching: matching) }
                    else { DispatchQueue.main.async {
                        self.denied = true
                        self.status = "Camera access is off. Enable Camera in Settings to scan or revisit."
                    } }
                }
            }
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: authorized(true)
            case .notDetermined: AVCaptureDevice.requestAccess(for: .video, completionHandler: authorized)
            default: authorized(false)
            }
        }
    }

    func stop() {
        ready = false
        queue.async {
            self.active = false
            self.generation += 1
            self.session.stopRunning()
            self.finish(.failure(FieldError("Capture stopped.")))
            DispatchQueue.main.async { self.frame = nil; self.ready = false }
        }
    }

    private func configure(front: Bool, matching: CaptureRecord?) {
        session.stopRunning()
        session.beginConfiguration()
        for input in session.inputs { session.removeInput(input) }
        for output in session.outputs { session.removeOutput(output) }
        session.sessionPreset = .photo
        target = matching
        notes = []
        tracker = LightTracker()
        settingsReady = false
        let position: AVCaptureDevice.Position = front ? .front : .back
        let preferred = matching.flatMap { AVCaptureDevice(uniqueID: $0.cameraID) }
        guard let camera = preferred ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
            ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else {
            session.commitConfiguration()
            fail("No camera is available. Open the sample courtyard or a saved project.")
            return
        }
        device = camera
        session.addInput(input)
        guard session.canAddOutput(photos) else { session.commitConfiguration(); fail("Still capture is unavailable."); return }
        session.addOutput(photos)
        guard session.canAddOutput(video) else { session.commitConfiguration(); fail("Video frames are unavailable."); return }
        session.addOutput(video)
        video.alwaysDiscardsLateVideoFrames = true
        video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        video.setSampleBufferDelegate(self, queue: queue)
        for output in [video as AVCaptureOutput, photos] {
            if let connection = output.connection(with: .video) {
                // The interface is portrait-only. Ask AVFoundation for that orientation on either sensor.
                if connection.isVideoOrientationSupported { connection.videoOrientation = .portrait }
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = false
                }
                if connection.isVideoStabilizationSupported { connection.preferredVideoStabilizationMode = .off }
            }
        }
        if let size = camera.activeFormat.supportedMaxPhotoDimensions.max(by: {
            Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height)
        }) { photos.maxPhotoDimensions = size }
        session.commitConfiguration()
        do {
            try camera.lockForConfiguration()
            defer { camera.unlockForConfiguration() }
            camera.videoZoomFactor = min(camera.maxAvailableVideoZoomFactor,
                max(camera.minAvailableVideoZoomFactor, matching?.zoom ?? 1))
            // A previous return visit may have left the device in custom exposure or focus.
            if camera.isExposureModeSupported(.continuousAutoExposure) { camera.exposureMode = .continuousAutoExposure }
            if camera.isFocusModeSupported(.continuousAutoFocus) { camera.focusMode = .continuousAutoFocus }
            if camera.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { camera.whiteBalanceMode = .continuousAutoWhiteBalance }
        } catch { notes.append("Initial metering settings unavailable") }
        session.startRunning()
        let opposite: AVCaptureDevice.Position = camera.position == .front ? .back : .front
        let switchable = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: opposite) != nil
        DispatchQueue.main.async { self.hasOtherCamera = switchable; self.status = "Settling camera settings…" }
        let run = generation
        // Allow automatic gain selection to settle before freezing the common balance.
        queue.asyncAfter(deadline: .now() + (matching == nil ? 1.0 : 0.1)) {
            guard self.active, self.generation == run else { return }
            self.applySettings(camera, matching: matching, generation: run)
        }
    }

    private func applySettings(_ camera: AVCaptureDevice, matching: CaptureRecord?, generation run: Int) {
        let group = DispatchGroup()
        do {
            try camera.lockForConfiguration()
            defer { camera.unlockForConfiguration() }
            if camera.isWhiteBalanceModeSupported(.locked) {
                if camera.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
                    let current = camera.deviceWhiteBalanceGains
                    let saved = matching?.gains ?? []
                    let desired = saved.count == 3 ? saved : [current.redGain, current.greenGain, current.blueGain]
                    let values = desired.map { max(1, min(camera.maxWhiteBalanceGain, $0)) }
                    group.enter()
                    camera.setWhiteBalanceModeLocked(with: .init(redGain: values[0], greenGain: values[1], blueGain: values[2])) { _ in group.leave() }
                } else {
                    camera.whiteBalanceMode = .locked
                    if matching != nil { notes.append("Custom white-balance gains unavailable") }
                }
            } else if matching != nil { notes.append("White-balance lock unavailable") }
            if let original = matching {
                if camera.isExposureModeSupported(.custom) {
                    let format = camera.activeFormat
                    let time = min(format.maxExposureDuration.seconds, max(format.minExposureDuration.seconds, original.seconds))
                    let iso = min(format.maxISO, max(format.minISO, original.iso))
                    group.enter()
                    camera.setExposureModeCustom(duration: CMTime(seconds: time, preferredTimescale: 1_000_000_000), iso: iso) { _ in group.leave() }
                } else { notes.append("Manual exposure unavailable") }
                if camera.isLockingFocusWithCustomLensPositionSupported {
                    group.enter()
                    camera.setFocusModeLocked(lensPosition: min(1, max(0, original.focus))) { _ in group.leave() }
                } else { notes.append("Manual focus unavailable") }
            }
        } catch { notes.append("Camera settings lock unavailable") }
        group.notify(queue: queue) {
            guard self.active, self.generation == run else { return }
            self.settingsReady = true
            self.postStatus()
        }
    }

    private func postStatus() {
        guard let device, settingsReady else { return }
        let side = device.position == .front ? "Front" : "Rear"
        let wb = device.whiteBalanceMode == .locked ? "WB locked" : "Same-frame auto WB"
        let message = ([side + " wide · " + wb] + notes).joined(separator: " · ")
        let available = session.isRunning && !session.isInterrupted
        DispatchQueue.main.async { self.status = message; self.ready = available }
    }

    private func fail(_ message: String) {
        DispatchQueue.main.async { self.status = message; self.ready = false; self.frame = nil }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let time = CACurrentMediaTime()
        guard active, time-lastFrame > 0.105, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastFrame = time
        let input = CIImage(cvPixelBuffer: buffer)
        let scale = min(1, 780 / max(input.extent.width, input.extent.height))
        let small = input.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let image = Renderer.context.createCGImage(small, from: small.extent.integral) else { return }
        let analysis = FrameAnalysis(image)
        let frame = CameraFrame(image: image, analysis: analysis, lights: tracker.update(analysis.candidates))
        DispatchQueue.main.async { self.frame = frame }
    }

    func shoot(completion: @escaping (Result<Photograph, Error>) -> Void) {
        guard !busy, ready else { completion(.failure(FieldError("Wait for the camera to be ready."))); return }
        busy = true
        queue.async {
            guard self.active, self.settingsReady, self.session.isRunning, !self.session.isInterrupted,
                  let device = self.device else {
                DispatchQueue.main.async { self.busy = false; completion(.failure(FieldError("Camera unavailable."))) }
                return
            }
            let gains = device.deviceWhiteBalanceGains
            var system = utsname()
            uname(&system)
            let hardware = withUnsafeBytes(of: &system.machine) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
            let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            settings.maxPhotoDimensions = self.photos.maxPhotoDimensions
            settings.flashMode = .off
            settings.photoQualityPrioritization = .speed
            self.atShutter = CaptureRecord(hardware: hardware, cameraID: device.uniqueID, lens: device.localizedName,
                front: device.position == .front, iso: device.iso, seconds: device.exposureDuration.seconds,
                gains: [gains.redGain, gains.greenGain, gains.blueGain], lockedWB: device.whiteBalanceMode == .locked,
                focus: device.lensPosition, width: 0, height: 0, zoom: device.videoZoomFactor, aperture: Double(device.lensAperture))
            self.requestID = settings.uniqueID
            self.pending = completion
            self.photos.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        queue.async {
            guard self.requestID == photo.resolvedSettings.uniqueID, var record = self.atShutter else { return }
            guard error == nil, let data = photo.fileDataRepresentation() else {
                self.pendingPhoto = .failure(error ?? FieldError("No photograph was delivered.")); return
            }
            let exif = photo.metadata[kCGImagePropertyExifDictionary as String] as? [String: Any]
            if let t = exif?[kCGImagePropertyExifExposureTime as String] as? NSNumber { record.seconds = t.doubleValue }
            if let iso = (exif?[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first { record.iso = iso.floatValue }
            record.width = Int(photo.resolvedSettings.photoDimensions.width)
            record.height = Int(photo.resolvedSettings.photoDimensions.height)
            let differences = self.notes + (self.target.map { record.mismatches(from: $0) } ?? [])
            self.pendingPhoto = .success(Photograph(data: data, record: record, differences: differences))
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        queue.async {
            guard self.requestID == resolvedSettings.uniqueID else { return }
            self.finish(error.map { .failure($0) } ?? self.pendingPhoto ?? .failure(FieldError("Capture incomplete.")))
        }
    }

    private func finish(_ result: Result<Photograph, Error>) {
        let callback = pending
        pending = nil
        pendingPhoto = nil
        requestID = nil
        atShutter = nil
        if let callback { DispatchQueue.main.async { self.busy = false; callback(result) } }
    }
}
