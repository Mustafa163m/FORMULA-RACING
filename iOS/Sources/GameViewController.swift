import UIKit
import SceneKit

final class GameViewController: UIViewController, SCNSceneRendererDelegate {
    private let sceneView = SCNView()
    private let scene = SCNScene()
    private let car = SCNNode()
    private let cameraNode = SCNNode()
    private let speedLabel = UILabel()
    private let lapLabel = UILabel()
    private let messageLabel = UILabel()
    private var throttle = false
    private var braking = false
    private var steering: CGFloat = 0
    private var speed: CGFloat = 0
    private var heading: CGFloat = 0
    private var lastUpdate: TimeInterval = 0
    private var lap = 1
    private var previousAngle: CGFloat = 0
    private var completedLaps = 0
    private var opponent: SCNNode?
    private var wheelNodes: [SCNNode] = []
    private var raceFinished = false

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupScene()
        setupInterface()
    }

    private func setupScene() {
        sceneView.frame = view.bounds
        sceneView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        sceneView.scene = scene
        sceneView.delegate = self
        sceneView.isPlaying = true
        sceneView.preferredFramesPerSecond = 60
        sceneView.antialiasingMode = .multisampling4X
        sceneView.backgroundColor = UIColor(red: 0.40, green: 0.68, blue: 0.88, alpha: 1)
        sceneView.autoenablesDefaultLighting = true
        sceneView.pointOfView = cameraNode
        view.addSubview(sceneView)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 520
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 950
        sun.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 5, 0)
        scene.rootNode.addChildNode(sun)

        buildEnvironment()
        buildCar()
        buildOpponent()
        buildCamera()
    }

    private func material(_ color: UIColor, roughness: CGFloat = 0.75) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.roughness.contents = roughness
        return m
    }

    private func buildEnvironment() {
        let grass = SCNFloor()
        grass.reflectivity = 0
        grass.firstMaterial = material(UIColor(red: 0.12, green: 0.34, blue: 0.18, alpha: 1))
        let floor = SCNNode(geometry: grass)
        floor.position.y = -0.12
        scene.rootNode.addChildNode(floor)

        let track = SCNTorus(ringRadius: 24, pipeRadius: 5)
        track.firstMaterial = material(UIColor(white: 0.13, alpha: 1))
        let trackNode = SCNNode(geometry: track)
        trackNode.eulerAngles.x = .pi / 2
        trackNode.position.y = 0
        scene.rootNode.addChildNode(trackNode)

        let inner = SCNTorus(ringRadius: 18.5, pipeRadius: 0.28)
        inner.firstMaterial = material(.white)
        let innerNode = SCNNode(geometry: inner)
        innerNode.eulerAngles.x = .pi / 2
        innerNode.position.y = 0.08
        scene.rootNode.addChildNode(innerNode)

        let outer = SCNTorus(ringRadius: 29.5, pipeRadius: 0.28)
        outer.firstMaterial = material(.white)
        let outerNode = SCNNode(geometry: outer)
        outerNode.eulerAngles.x = .pi / 2
        outerNode.position.y = 0.08
        scene.rootNode.addChildNode(outerNode)

        for index in 0..<36 {
            let angle = CGFloat(index) * (.pi * 2 / 36)
            let x = cos(angle) * 24
            let z = sin(angle) * 24
            let curb = SCNBox(width: 2.0, height: 0.12, length: 0.75, chamferRadius: 0.04)
            curb.firstMaterial = material(index.isMultiple(of: 2) ? .systemRed : .white)
            let node = SCNNode(geometry: curb)
            node.position = SCNVector3(Float(x), 0.08, Float(z))
            node.eulerAngles.y = Float(-angle)
            scene.rootNode.addChildNode(node)
        }

        for i in 0..<18 {
            let angle = CGFloat(i) * (.pi * 2 / 18)
            let tree = SCNCone(topRadius: 0, bottomRadius: 1.1, height: 3.8)
            tree.firstMaterial = material(UIColor(red: 0.06, green: 0.25, blue: 0.10, alpha: 1))
            let node = SCNNode(geometry: tree)
            node.position = SCNVector3(Float(cos(angle) * 37), 1.8, Float(sin(angle) * 37))
            scene.rootNode.addChildNode(node)
            let trunk = SCNCylinder(radius: 0.22, height: 1.1)
            trunk.firstMaterial = material(.brown)
            let trunkNode = SCNNode(geometry: trunk)
            trunkNode.position.y = -1.9
            node.addChildNode(trunkNode)
        }

        let startLine = SCNBox(width: 10, height: 0.035, length: 0.45, chamferRadius: 0)
        startLine.firstMaterial = material(.white)
        let lineNode = SCNNode(geometry: startLine)
        lineNode.position = SCNVector3(24, 0.04, 0)
        scene.rootNode.addChildNode(lineNode)
    }

    private func makeWheel() -> SCNNode {
        let wheel = SCNCylinder(radius: 0.38, height: 0.24)
        wheel.firstMaterial = material(UIColor(white: 0.025, alpha: 1))
        let node = SCNNode(geometry: wheel)
        node.eulerAngles.z = .pi / 2
        return node
    }

    private func buildCar() {
        let body = SCNBox(width: 1.55, height: 0.42, length: 3.1, chamferRadius: 0.22)
        body.firstMaterial = material(UIColor(red: 0.82, green: 0.04, blue: 0.07, alpha: 1), roughness: 0.28)
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position.y = 0.62
        car.addChildNode(bodyNode)

        let nose = SCNCone(topRadius: 0.08, bottomRadius: 0.55, height: 1.55)
        nose.firstMaterial = material(UIColor(red: 0.92, green: 0.08, blue: 0.08, alpha: 1), roughness: 0.3)
        let noseNode = SCNNode(geometry: nose)
        noseNode.position = SCNVector3(0, 0.57, -1.85)
        noseNode.eulerAngles.x = .pi / 2
        car.addChildNode(noseNode)

        let cockpit = SCNSphere(radius: 0.48)
        cockpit.firstMaterial = material(UIColor(white: 0.045, alpha: 1), roughness: 0.18)
        let cockpitNode = SCNNode(geometry: cockpit)
        cockpitNode.scale = SCNVector3(0.8, 0.48, 1.1)
        cockpitNode.position = SCNVector3(0, 0.94, -0.15)
        car.addChildNode(cockpitNode)

        for x: Float in [-0.88, 0.88] {
            for z: Float in [-1.0, 1.0] {
                let wheel = makeWheel()
                wheel.position = SCNVector3(x, 0.4, z)
                car.addChildNode(wheel)
                wheelNodes.append(wheel)
            }
        }

        let wing = SCNBox(width: 2.0, height: 0.12, length: 0.42, chamferRadius: 0.04)
        wing.firstMaterial = material(.black)
        let wingNode = SCNNode(geometry: wing)
        wingNode.position = SCNVector3(0, 0.88, 1.35)
        car.addChildNode(wingNode)

        car.position = SCNVector3(24, 0, 2.5)
        car.eulerAngles.y = -.pi / 2
        scene.rootNode.addChildNode(car)
    }

    private func buildOpponent() {
        let rival = SCNNode()
        let shell = SCNBox(width: 1.5, height: 0.55, length: 3.0, chamferRadius: 0.18)
        shell.firstMaterial = material(UIColor(red: 0.05, green: 0.24, blue: 0.82, alpha: 1), roughness: 0.3)
        let shellNode = SCNNode(geometry: shell)
        shellNode.position.y = 0.62
        rival.addChildNode(shellNode)
        let cockpit = SCNSphere(radius: 0.43)
        cockpit.firstMaterial = material(.black)
        let cockpitNode = SCNNode(geometry: cockpit)
        cockpitNode.position.y = 1.0
        rival.addChildNode(cockpitNode)
        rival.position = SCNVector3(24, 0, -2.8)
        rival.eulerAngles.y = -.pi / 2
        scene.rootNode.addChildNode(rival)
        opponent = rival
    }

    private func buildCamera() {
        let camera = SCNCamera()
        camera.fieldOfView = 70
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(24, 7, 12)
        cameraNode.eulerAngles = SCNVector3(-0.28, 0, 0)
        scene.rootNode.addChildNode(cameraNode)
    }

    private func setupInterface() {
        func label(_ text: String, size: CGFloat, alignment: NSTextAlignment) -> UILabel {
            let label = UILabel()
            label.text = text
            label.textColor = .white
            label.font = .monospacedDigitSystemFont(ofSize: size, weight: .bold)
            label.textAlignment = alignment
            label.layer.shadowColor = UIColor.black.cgColor
            label.layer.shadowRadius = 4
            label.layer.shadowOpacity = 0.9
            return label
        }
        speedLabel.frame = CGRect(x: 24, y: 18, width: 150, height: 42)
        speedLabel.text = "000 km/h"
        speedLabel.font = .monospacedDigitSystemFont(ofSize: 27, weight: .black)
        speedLabel.textColor = .white
        view.addSubview(speedLabel)

        lapLabel.frame = CGRect(x: view.bounds.width - 150, y: 20, width: 125, height: 35)
        lapLabel.autoresizingMask = [.flexibleLeftMargin]
        lapLabel.text = "LAP 1 / 3"
        lapLabel.textColor = .white
        lapLabel.font = .boldSystemFont(ofSize: 20)
        lapLabel.textAlignment = .right
        view.addSubview(lapLabel)

        messageLabel.frame = CGRect(x: 0, y: 18, width: view.bounds.width, height: 30)
        messageLabel.autoresizingMask = [.flexibleWidth]
        messageLabel.text = "FORMULA RACING  •  PRACTICE"
        messageLabel.textColor = .white
        messageLabel.font = .boldSystemFont(ofSize: 15)
        messageLabel.textAlignment = .center
        view.addSubview(messageLabel)

        addControl(title: "◀", frame: CGRect(x: 28, y: view.bounds.height - 112, width: 76, height: 76), action: .left)
        addControl(title: "▶", frame: CGRect(x: 116, y: view.bounds.height - 112, width: 76, height: 76), action: .right)
        addControl(title: "BRAKE", frame: CGRect(x: view.bounds.width - 204, y: view.bounds.height - 100, width: 82, height: 64), action: .brake)
        addControl(title: "THROTTLE", frame: CGRect(x: view.bounds.width - 112, y: view.bounds.height - 112, width: 94, height: 76), action: .throttle)
    }

    private enum Control { case left, right, brake, throttle }

    private func addControl(title: String, frame: CGRect, action: Control) {
        let button = UIButton(type: .system)
        button.frame = frame
        button.autoresizingMask = [.flexibleTopMargin, .flexibleLeftMargin]
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = .boldSystemFont(ofSize: title.count > 2 ? 13 : 30)
        button.backgroundColor = UIColor.black.withAlphaComponent(0.48)
        button.layer.cornerRadius = 16
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.65).cgColor
        switch action {
        case .left: button.addTarget(self, action: #selector(leftDown), for: .touchDown); button.addTarget(self, action: #selector(steerEnd), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        case .right: button.addTarget(self, action: #selector(rightDown), for: .touchDown); button.addTarget(self, action: #selector(steerEnd), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        case .brake: button.addTarget(self, action: #selector(brakeDown), for: .touchDown); button.addTarget(self, action: #selector(pedalEnd), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        case .throttle: button.addTarget(self, action: #selector(throttleDown), for: .touchDown); button.addTarget(self, action: #selector(pedalEnd), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        }
        view.addSubview(button)
    }

    @objc private func leftDown() { steering = -1 }
    @objc private func rightDown() { steering = 1 }
    @objc private func steerEnd() { steering = 0 }
    @objc private func brakeDown() { braking = true }
    @objc private func throttleDown() { throttle = true }
    @objc private func pedalEnd() { braking = false; throttle = false }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = CGFloat(min(time - (lastUpdate == 0 ? time : lastUpdate), 1.0 / 20.0))
        lastUpdate = time
        if !raceFinished {
            if throttle { speed = min(speed + 46 * dt, 285) }
            else { speed = max(speed - 10 * dt, 0) }
            if braking { speed = max(speed - 115 * dt, 0) }
        } else {
            speed = max(speed - 65 * dt, 0)
        }
        let steeringFactor = min(speed / 90, 1)
        heading += steering * dt * steeringFactor * 1.35

        let distance = speed * dt * 0.075
        car.position.x += sin(Float(heading)) * Float(distance)
        car.position.z -= cos(Float(heading)) * Float(distance)
        car.eulerAngles.y = Float(-.pi / 2 - heading)
        for wheel in wheelNodes { wheel.eulerAngles.x -= Float(distance * 2.8) }

        let dx = CGFloat(car.position.x - 24)
        let dz = CGFloat(car.position.z)
        let radius = sqrt(dx * dx + dz * dz)
        if radius < 18.0 || radius > 30.5 {
            speed = max(speed - 32 * dt, 55)
        }
        let angle = atan2(dz, dx)
        var delta = angle - previousAngle
        if delta > .pi { delta -= .pi * 2 }
        if delta < -.pi { delta += .pi * 2 }
        if previousAngle != 0 && delta > 0.045 && angle < -2.8 {
            completedLaps += 1
            lap = min(completedLaps + 1, 3)
            DispatchQueue.main.async { self.lapLabel.text = "LAP \(self.lap) / 3" }
        }
        previousAngle = angle

        if let rival = opponent {
            let a = CGFloat(time * 0.17)
            rival.position = SCNVector3(Float(24 + cos(a) * 24), 0, Float(sin(a) * 24))
            rival.eulerAngles.y = Float(-a - .pi / 2)
        }

        let target = SCNVector3(car.position.x + Float(sin(heading) * 7), 6.2, car.position.z + Float(cos(heading) * 7))
        cameraNode.position = SCNVector3(
            cameraNode.position.x + (target.x - cameraNode.position.x) * 0.12,
            cameraNode.position.y + (target.y - cameraNode.position.y) * 0.08,
            cameraNode.position.z + (target.z - cameraNode.position.z) * 0.12
        )
        cameraNode.look(at: SCNVector3(car.position.x, 0.6, car.position.z))
        DispatchQueue.main.async {
            self.speedLabel.text = String(format: "%03d km/h", Int(self.speed))
        }
    }
}
