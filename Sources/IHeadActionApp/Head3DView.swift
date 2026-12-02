import AppKit
import SceneKit
import SwiftUI

/// Sleek Apple Spatial-Audio-style minimalist 3D head visualization (universal for AirPods & AirPods Max).
struct Head3DView: NSViewRepresentable {
    var pitchDeg: Double
    var yawDeg: Double
    var rollDeg: Double

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.allowsCameraControl = false
        view.antialiasingMode = .multisampling4X

        let scene = SCNScene()
        view.scene = scene

        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = 32
        cameraNode.position = SCNVector3(0, 0.02, 3.35)
        scene.rootNode.addChildNode(cameraNode)

        // Soft diffused studio lighting (no harsh plastic glare)
        let keyLight = SCNNode()
        keyLight.light = SCNLight()
        keyLight.light?.type = .directional
        keyLight.light?.intensity = 650
        keyLight.light?.color = NSColor(white: 0.96, alpha: 1.0)
        keyLight.eulerAngles = SCNVector3(-0.55, 0.35, 0)
        scene.rootNode.addChildNode(keyLight)

        let rimLight = SCNNode()
        rimLight.light = SCNLight()
        rimLight.light?.type = .directional
        rimLight.light?.intensity = 420
        rimLight.light?.color = NSColor.systemCyan.withAlphaComponent(0.75)
        rimLight.eulerAngles = SCNVector3(0.3, CGFloat.pi - 0.5, 0)
        scene.rootNode.addChildNode(rimLight)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 520
        ambient.light?.color = NSColor(white: 0.72, alpha: 1.0)
        scene.rootNode.addChildNode(ambient)

        let headRoot = buildMinimalHeadNode()
        scene.rootNode.addChildNode(headRoot)
        context.coordinator.headRoot = headRoot

        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        guard let headRoot = context.coordinator.headRoot else { return }

        let pitchRad = clamp(pitchDeg, min: -45, max: 45) * .pi / 180.0
        let yawRad = clamp(yawDeg, min: -60, max: 60) * .pi / 180.0
        let rollRad = clamp(rollDeg, min: -35, max: 35) * .pi / 180.0

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.06
        // SceneKit (+X right, +Y up, +Z toward viewer):
        // - CoreMotion pitch > 0 (looking up) -> -X rotation tilts visor UP
        // - CoreMotion yaw > 0 (looking left)  -> -Y rotation turns visor LEFT
        // - CoreMotion roll > 0 (tilting right)-> -Z rotation tilts top RIGHT
        headRoot.eulerAngles = SCNVector3(-pitchRad, -yawRad, -rollRad)
        SCNTransaction.commit()
    }

    private func clamp(_ value: Double, min minVal: Double, max maxVal: Double) -> Double {
        Swift.max(minVal, Swift.min(maxVal, value))
    }

    private func buildMinimalHeadNode() -> SCNNode {
        let root = SCNNode()

        // Satin frosted titanium-gray material (Apple Control Center aesthetic)
        let shellMat = SCNMaterial()
        shellMat.diffuse.contents = NSColor(white: 0.78, alpha: 0.92)
        shellMat.roughness.contents = 0.62
        shellMat.metalness.contents = 0.18
        shellMat.lightingModel = .physicallyBased

        // Subtle dark slate visor material so facing direction is unmistakable
        let visorMat = SCNMaterial()
        visorMat.diffuse.contents = NSColor(red: 0.12, green: 0.16, blue: 0.22, alpha: 0.96)
        visorMat.roughness.contents = 0.22
        visorMat.metalness.contents = 0.5
        visorMat.emission.contents = NSColor.systemCyan.withAlphaComponent(0.22)
        visorMat.lightingModel = .physicallyBased

        // Glowing directional indicator line / spatial arc
        let glowMat = SCNMaterial()
        glowMat.diffuse.contents = NSColor.systemCyan
        glowMat.emission.contents = NSColor.systemCyan.withAlphaComponent(0.75)
        glowMat.roughness.contents = 0.2
        glowMat.lightingModel = .physicallyBased

        // Sleek sculpted head silhouette (centered at origin)
        let headGeo = SCNSphere(radius: 0.56)
        headGeo.segmentCount = 64
        headGeo.materials = [shellMat]
        let head = SCNNode(geometry: headGeo)
        head.scale = SCNVector3(0.88, 1.06, 0.98)
        head.position = SCNVector3(0, 0.06, 0)
        root.addChildNode(head)

        // Sleek curved front spatial visor (clearly shows head gaze direction without cartoon eyes/nose)
        let visorGeo = SCNCylinder(radius: 0.515, height: 0.17)
        visorGeo.radialSegmentCount = 64
        visorGeo.materials = [visorMat]
        let visor = SCNNode(geometry: visorGeo)
        visor.scale = SCNVector3(0.90, 1.0, 0.99)
        visor.position = SCNVector3(0, 0.13, 0.07)
        // Clip rear half visually by embedding slightly forward; add glowing center brow strip
        root.addChildNode(visor)

        // Crisp glowing front orientation arc (wraps around front face only)
        let arcGeo = SCNTorus(ringRadius: 0.48, pipeRadius: 0.018)
        arcGeo.ringSegmentCount = 48
        arcGeo.pipeSegmentCount = 16
        arcGeo.materials = [glowMat]
        let arc = SCNNode(geometry: arcGeo)
        arc.scale = SCNVector3(0.92, 1.0, 1.0)
        arc.position = SCNVector3(0, 0.13, 0.10)
        root.addChildNode(arc)

        // Subtle forward nose-bridge / gaze pointer pill embedded cleanly on the visor front
        let gazeGeo = SCNCapsule(capRadius: 0.024, height: 0.14)
        gazeGeo.materials = [glowMat]
        let gaze = SCNNode(geometry: gazeGeo)
        gaze.position = SCNVector3(0, 0.13, 0.57)
        root.addChildNode(gaze)

        // Subtle universal ear-cup / audio rings on left & right (works for AirPods & AirPods Max)
        for side in [-1.0, 1.0] {
            let cupGeo = SCNCylinder(radius: 0.17, height: 0.07)
            cupGeo.radialSegmentCount = 36
            cupGeo.materials = [shellMat]
            let cup = SCNNode(geometry: cupGeo)
            cup.eulerAngles = SCNVector3(0, 0, CGFloat.pi / 2)
            cup.position = SCNVector3(side * 0.50, 0.06, -0.02)
            root.addChildNode(cup)

            let ringGeo = SCNTorus(ringRadius: 0.16, pipeRadius: 0.014)
            ringGeo.ringSegmentCount = 32
            ringGeo.materials = [glowMat]
            let ring = SCNNode(geometry: ringGeo)
            ring.eulerAngles = SCNVector3(0, 0, CGFloat.pi / 2)
            ring.position = SCNVector3(side * 0.535, 0.06, -0.02)
            root.addChildNode(ring)
        }

        // Minimalist neck taper at bottom
        let neckGeo = SCNCylinder(radius: 0.20, height: 0.32)
        neckGeo.radialSegmentCount = 36
        neckGeo.materials = [shellMat]
        let neck = SCNNode(geometry: neckGeo)
        neck.position = SCNVector3(0, -0.54, -0.02)
        root.addChildNode(neck)

        return root
    }

    final class Coordinator {
        var headRoot: SCNNode?
    }
}
