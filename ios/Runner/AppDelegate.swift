import Flutter
import UIKit
import AVFoundation
import ActivityKit
import SwiftUI
import MediaPlayer

// 使用正确的 Bundle ID
private let channelName = "im.coinchat.treehole/audio_control"

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var methodChannel: FlutterMethodChannel?
  private var nowPlayingInfo = [String: Any]()
  
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // MethodChannel 依赖 FlutterViewController.binaryMessenger，
    // 采用 UIScene 后窗口在 scene(_:willConnectTo:options:) 中才创建，
    // 因此初始化移入 configureMethodChannel，由 SceneDelegate 在连接完成后调用。

    // 配置音频会话
    do {
      try AVAudioSession.sharedInstance().setCategory(
        .playback,
        mode: .default,
        policy: .longFormAudio,
        options: [.allowAirPlay, .allowBluetooth]
      )
      try AVAudioSession.sharedInstance().setActive(true)
    } catch {
      print("Failed to set audio session category. Error: \(error)")
    }
    
    // 设置初始播放信息
    setupInitialNowPlaying()
    
    if #available(iOS 16.2, *) {
      // 注册活动类型
      do {
        let initialState = MusicAttributes.MusicState(
          title: "",
          artist: "",
          coverUrl: "",
          isPlaying: false
        )
        
        if let activity = try? Activity<MusicAttributes>.request(
          attributes: MusicAttributes(),
          contentState: initialState,
          pushType: nil
        ) {
          print("Requested Live Activity with ID: \(activity.id)")
        }
      } catch {
        print("Error requesting Live Activity: \(error.localizedDescription)")
      }
    }
    
    GeneratedPluginRegistrant.register(with: self)
    
    // 设置远程控制命令
    setupRemoteControl()
    
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // UIScene 连接完成后，由 SceneDelegate 调用，建立 Flutter 与原生之间的 MethodChannel
  func configureMethodChannel(with messenger: FlutterBinaryMessenger) {
    methodChannel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: messenger
    )

    methodChannel?.setMethodCallHandler { [weak self] (call, result) in
      guard let self = self else { return }

      switch call.method {
      case "updateNowPlaying":
        if let args = call.arguments as? [String: Any],
           let title = args["title"] as? String,
           let artist = args["artist"] as? String,
           let duration = args["duration"] as? Double,
           let currentTime = args["currentTime"] as? Double,
           let isPlaying = args["isPlaying"] as? Bool,
           let coverUrl = args["coverUrl"] as? String {

          self.updateNowPlayingInfo(
            title: title,
            artist: artist,
            duration: duration,
            currentTime: currentTime,
            isPlaying: isPlaying,
            coverUrl: coverUrl
          )
          result(nil)
        } else {
          result(FlutterError(code: "INVALID_ARGUMENTS",
                              message: "Invalid arguments for updateNowPlaying",
                              details: nil))
        }

      case "setupRemoteControl":
        // 不再需要手动设置远程控制，让 just_audio_background 完全管理
        result(nil)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func setupInitialNowPlaying() {
    // 设置初始播放信息
    nowPlayingInfo[MPMediaItemPropertyTitle] = "未在播放"
    nowPlayingInfo[MPMediaItemPropertyArtist] = "PO Tunes"
    nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate] = 0.0
    
    // 更新控制中心
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
  }
  
  private func setupRemoteControl() {
    let commandCenter = MPRemoteCommandCenter.shared()
    
    // 启用所有命令并添加处理器
    // 这是 iOS 控制中心显示按钮的必要条件
    
    commandCenter.playCommand.isEnabled = true
    commandCenter.playCommand.addTarget { [weak self] _ in
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: ["action": "play"])
      return .success
    }
    
    commandCenter.pauseCommand.isEnabled = true
    commandCenter.pauseCommand.addTarget { [weak self] _ in
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: ["action": "pause"])
      return .success
    }
    
    commandCenter.togglePlayPauseCommand.isEnabled = true
    commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: ["action": "togglePlayPause"])
      return .success
    }
    
    commandCenter.nextTrackCommand.isEnabled = true
    commandCenter.nextTrackCommand.addTarget { [weak self] _ in
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: ["action": "next"])
      return .success
    }
    
    commandCenter.previousTrackCommand.isEnabled = true
    commandCenter.previousTrackCommand.addTarget { [weak self] _ in
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: ["action": "previous"])
      return .success
    }
    
    commandCenter.changePlaybackPositionCommand.isEnabled = true
    commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: [
        "action": "seek",
        "position": positionEvent.positionTime
      ])
      return .success
    }
    
    print("Remote control commands configured")
  }
  
  private var remoteControlConfigured = false
  private var currentCoverUrl: String?
  private var cachedArtworkUrl: String?
  private var cachedArtwork: MPMediaItemArtwork?
  private var coverDataTask: URLSessionDataTask?
  
  private func updateNowPlayingInfo(
    title: String,
    artist: String,
    duration: Double,
    currentTime: Double,
    isPlaying: Bool,
    coverUrl: String? = nil
  ) {
    // 只在第一次时配置远程控制命令
    if !remoteControlConfigured {
      configureRemoteCommands()
      remoteControlConfigured = true
    }
    
    // 更新基本信息
    nowPlayingInfo[MPMediaItemPropertyTitle] = title
    nowPlayingInfo[MPMediaItemPropertyArtist] = artist
    nowPlayingInfo[MPMediaItemPropertyPlaybackDuration] = duration
    nowPlayingInfo[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
    nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
    
    // 设置媒体类型为音频
    nowPlayingInfo[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue
    
    // 设置是否支持实时播放（非直播）
    nowPlayingInfo[MPNowPlayingInfoPropertyIsLiveStream] = false
    
    // 设置播放队列信息，告诉系统有多首歌曲
    nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackQueueIndex] = 0
    nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackQueueCount] = 2
    
    // 封面按 URL 去重，防止进度更新重复发起网络请求以及旧封面覆盖新曲目
    let normalizedCoverUrl = (coverUrl?.isEmpty == false) ? coverUrl : nil
    if normalizedCoverUrl != currentCoverUrl {
      currentCoverUrl = normalizedCoverUrl
      coverDataTask?.cancel()
      coverDataTask = nil

      if let coverUrlString = normalizedCoverUrl {
        if coverUrlString == cachedArtworkUrl, let artwork = cachedArtwork {
          nowPlayingInfo[MPMediaItemPropertyArtwork] = artwork
        } else {
          nowPlayingInfo.removeValue(forKey: MPMediaItemPropertyArtwork)
          if let url = URL(string: coverUrlString) {
            let task = URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
              guard let self = self,
                    let imageData = data,
                    let image = UIImage(data: imageData) else {
                return
              }

              let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
              DispatchQueue.main.async {
                guard self.currentCoverUrl == coverUrlString else {
                  return
                }
                self.cachedArtworkUrl = coverUrlString
                self.cachedArtwork = artwork
                self.nowPlayingInfo[MPMediaItemPropertyArtwork] = artwork
                MPNowPlayingInfoCenter.default().nowPlayingInfo = self.nowPlayingInfo
              }
            }
            coverDataTask = task
            task.resume()
          }
        }
      } else {
        nowPlayingInfo.removeValue(forKey: MPMediaItemPropertyArtwork)
      }
    } else if let coverUrlString = normalizedCoverUrl,
              coverUrlString == cachedArtworkUrl,
              let artwork = cachedArtwork {
      nowPlayingInfo[MPMediaItemPropertyArtwork] = artwork
    }
    
    // 立即更新控制中心（不等待封面加载）
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
  }
  
  private func configureRemoteCommands() {
    let commandCenter = MPRemoteCommandCenter.shared()
    
    // 先移除所有现有的 target
    commandCenter.playCommand.removeTarget(nil)
    commandCenter.pauseCommand.removeTarget(nil)
    commandCenter.togglePlayPauseCommand.removeTarget(nil)
    commandCenter.nextTrackCommand.removeTarget(nil)
    commandCenter.previousTrackCommand.removeTarget(nil)
    commandCenter.changePlaybackPositionCommand.removeTarget(nil)
    
    // 启用并添加 target
    commandCenter.playCommand.isEnabled = true
    commandCenter.playCommand.addTarget { [weak self] _ in
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: ["action": "play"])
      return .success
    }
    
    commandCenter.pauseCommand.isEnabled = true
    commandCenter.pauseCommand.addTarget { [weak self] _ in
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: ["action": "pause"])
      return .success
    }
    
    commandCenter.togglePlayPauseCommand.isEnabled = true
    commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: ["action": "togglePlayPause"])
      return .success
    }
    
    commandCenter.nextTrackCommand.isEnabled = true
    commandCenter.nextTrackCommand.addTarget { [weak self] _ in
      print("Next track command received")
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: ["action": "next"])
      return .success
    }
    
    commandCenter.previousTrackCommand.isEnabled = true
    commandCenter.previousTrackCommand.addTarget { [weak self] _ in
      print("Previous track command received")
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: ["action": "previous"])
      return .success
    }
    
    commandCenter.changePlaybackPositionCommand.isEnabled = true
    commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      self?.methodChannel?.invokeMethod("controlCenterEvent", arguments: [
        "action": "seek",
        "position": positionEvent.positionTime
      ])
      return .success
    }
    
    print("Remote commands configured - nextTrackCommand.isEnabled: \(commandCenter.nextTrackCommand.isEnabled)")
  }
}

// MARK: - UIScene 适配
// Xcode 27 / iOS 27 起要求应用采用 UIScene 生命周期，旧的 window 方式会启动即闪退。
// 这里在场景连接时创建窗口、装载 Main.storyboard 中的 FlutterViewController，
// 并把窗口回填给 FlutterAppDelegate，保证插件注册与 MethodChannel 正常初始化。
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene else { return }

    let window = UIWindow(windowScene: windowScene)
    let storyboard = UIStoryboard(name: "Main", bundle: nil)
    window.rootViewController = storyboard.instantiateInitialViewController()
    self.window = window
    window.makeKeyAndVisible()

    // FlutterAppDelegate 通过 window.rootViewController 查找 Flutter 引擎以注册插件
    if let appDelegate = UIApplication.shared.delegate as? FlutterAppDelegate {
      appDelegate.window = window
    }

    if let flutterVC = window.rootViewController as? FlutterViewController,
       let appDelegate = UIApplication.shared.delegate as? AppDelegate {
      appDelegate.configureMethodChannel(with: flutterVC.binaryMessenger)
    }
  }
}
