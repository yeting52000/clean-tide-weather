import 'package:geolocator/geolocator.dart';
import '../models/place.dart';

/// 定位：可选功能。不给权限也能用（用固定「烟台开发区」兜底）。
/// 只有用户主动点「使用当前位置」时才会申请，绝不偷偷弹权限框。
class LocationService {
  static Future<Place?> current() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return null;

    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return null; // 拒绝了就当没这功能，不纠缠
    }

    final pos = await Geolocator.getCurrentPosition();
    return Place(
      name: '当前位置',
      lat: pos.latitude,
      lon: pos.longitude,
    );
  }
}
