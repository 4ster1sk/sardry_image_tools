package com.tomadoi.app.sardry_image_tools

import io.flutter.embedding.engine.plugins.FlutterPlugin

/** sardry_image_tools の Android 側プラグイン。 */
class SardryImageToolsPlugin : FlutterPlugin {
    private var imageChannel: ImageChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        imageChannel?.dispose()
        imageChannel = ImageChannel(binding.binaryMessenger)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        imageChannel?.dispose()
        imageChannel = null
    }
}
