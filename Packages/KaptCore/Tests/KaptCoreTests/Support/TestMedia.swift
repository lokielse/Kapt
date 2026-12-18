import CoreMedia

extension CMTime {
    static func seconds(_ s: Double) -> CMTime { CMTime(seconds: s, preferredTimescale: 600) }
}
