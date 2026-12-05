import 'package:get/get.dart';
import '../controllers/app_controller.dart';
import '../controllers/home_controller.dart';
import '../controllers/search_controller.dart';
import '../controllers/top_charts_controller.dart';
import '../controllers/navigation_controller.dart';
import '../services/audio_service.dart';
import '../services/user_service.dart';
import '../services/ws_sync_service.dart';

class InitialBinding implements Bindings {
  @override
  void dependencies() {
    // 服务
    Get.put(UserService(), permanent: true);
    Get.put(AudioService(), permanent: true);
    Get.put(WsSyncService(), permanent: true);

    // 初始化 AppController
    Get.put(AppController());

    // 控制器
    Get.put(NavigationController(), permanent: true);
    Get.put(HomeController());
    Get.put(TopChartsController());
    Get.put(MusicSearchController());
  }
}
