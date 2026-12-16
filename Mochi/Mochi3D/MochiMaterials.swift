import SceneKit
import UIKit

/// Materials matching the web app's: matte soft-touch orange with fine print-layer lines,
/// glossy ink for the face, bone for the sweat drop, and an unlit glowing star.
struct MochiMaterials {
    let body: SCNMaterial
    let stem: SCNMaterial
    let ink: SCNMaterial
    let bone: SCNMaterial
    let glow: SCNMaterial

    init(quality: MochiQuality) {
        body = Self.physical(Palette.orange, roughness: 0.62)
        body.shaderModifiers = [.surface: Self.bodySurface(lines: 46, quality: quality)]
        stem = Self.physical(Palette.deep, roughness: 0.55)
        stem.shaderModifiers = [.surface: Self.sheenOnly]
        ink = Self.physical(Palette.ink, roughness: 0.3)
        ink.clearCoat.contents = 1.0
        ink.clearCoatRoughness.contents = 0.18
        bone = Self.physical(Palette.bone, roughness: 0.25)
        bone.clearCoat.contents = 0.6
        bone.clearCoatRoughness.contents = 0.2
        glow = SCNMaterial()
        glow.lightingModel = .constant
        glow.diffuse.contents = UIColor.black
        glow.emission.contents = Palette.hot
        glow.emission.intensity = 2.5
    }

    func material(for name: String) -> SCNMaterial {
        switch name {
        case "Body", "FootL", "FootR", "ArmL", "ArmR": body
        case "StemA", "StemB": stem
        case "EyeL", "EyeR", "Mouth": ink
        case "Sweat": bone
        default: glow
        }
    }

    private static func physical(_ color: UIColor, roughness: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = roughness
        m.metalness.contents = 0.0
        return m
    }

    /// Port of the onBeforeCompile patch in sparkParts.ts: object-space noise roughens the surface,
    /// and horizontal print lines bend the normal, faded out where they would alias. A soft rim stands
    /// in for three's sheen.
    private static func bodySurface(lines: Float, quality: MochiQuality) -> String {
        """
        #pragma declaration
        float sparkHash(float3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
        float sparkNoise(float3 x) {
            float3 i = floor(x); float3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
            return mix(mix(mix(sparkHash(i), sparkHash(i + float3(1,0,0)), f.x), mix(sparkHash(i + float3(0,1,0)), sparkHash(i + float3(1,1,0)), f.x), f.y),
                       mix(mix(sparkHash(i + float3(0,0,1)), sparkHash(i + float3(1,0,1)), f.x), mix(sparkHash(i + float3(0,1,1)), sparkHash(i + float3(1,1,1)), f.x), f.y), f.z);
        }
        #pragma body
        float3 sp = (scn_node.inverseModelViewTransform * float4(_surface.position, 1.0)).xyz;
        float3 up = normalize((scn_node.modelViewTransform * float4(0.0, 1.0, 0.0, 0.0)).xyz);
        float grain = sparkNoise(sp * 90.0) - 0.5;
        _surface.roughness = clamp(_surface.roughness + grain * 0.12, 0.05, 1.0);
        float3 n = _surface.normal;
        float ly = sp.y * \(String(format: "%.1f", lines)) + 0.35 * sparkNoise(sp * float3(5.0, 0.0, 5.0));
        float fw = fwidth(ly);
        float slope = cos(3.14159265 * fract(ly)) * (1.0 - smoothstep(0.22, 0.6, fw));
        float3 upT = up - n * dot(up, n);
        float3 grainT = float3(sparkNoise(sp * 140.0 + 7.0), sparkNoise(sp * 140.0 + 19.0), sparkNoise(sp * 140.0 + 31.0)) - 0.5;
        n = normalize(n - upT * slope * 0.085 + grainT * 0.05);
        _surface.normal = n;
        float rim = pow(1.0 - saturate(dot(n, normalize(-_surface.position))), 3.0);
        _surface.emission.rgb += float3(1.0, 0.62, 0.47) * rim * 0.045;
        """
    }

    private static let sheenOnly = """
    #pragma body
    float rim = pow(1.0 - saturate(dot(_surface.normal, normalize(-_surface.position))), 3.0);
    _surface.emission.rgb += float3(1.0, 0.72, 0.6) * rim * 0.05;
    """
}
