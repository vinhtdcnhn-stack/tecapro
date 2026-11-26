import 'package:material_ui/material_ui.dart';

/// Ngưỡng tablet: cạnh ngắn ≥ 600dp. Điện thoại → thẻ + sheet; tablet → bảng nhiều cột /
/// danh sách–chi tiết (giống web).
const double kTabletBreakpoint = 600;

bool isTablet(BuildContext context) => MediaQuery.sizeOf(context).shortestSide >= kTabletBreakpoint;

/// Chọn bố cục theo cỡ màn hình. Mọi màn có dữ liệu dạng bảng nên dựng qua widget này.
class Responsive extends StatelessWidget {
  const Responsive({super.key, required this.phone, required this.tablet});
  final WidgetBuilder phone;
  final WidgetBuilder tablet;

  @override
  Widget build(BuildContext context) => isTablet(context) ? tablet(context) : phone(context);
}
