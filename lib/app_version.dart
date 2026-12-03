/// App 版本号显示（App 右上角 ⓘ「版本信息」里读这里）。
///
/// 规则：每次升 pubspec.yaml 的 version 时，同步改下面两个数：
///   - appVersion = version 的「+」前半段（如 1.1.47）
///   - appBuild   = version 的「+」后半段（如 49）
/// 这样用户装完包点一下就能确认自己装的是哪一版，不用记。
const String appVersion = '1.1.69';
const int appBuild = 71;
