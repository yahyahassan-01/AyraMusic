package me.ayra.music.ytm

import android.util.Log
import dev.maxrave.pipepipe.extractor.NewPipe
import dev.maxrave.pipepipe.extractor.ServiceList
import dev.maxrave.pipepipe.extractor.downloader.CancellableCall
import dev.maxrave.pipepipe.extractor.downloader.Downloader
import dev.maxrave.pipepipe.extractor.downloader.Request
import dev.maxrave.pipepipe.extractor.downloader.Response
import dev.maxrave.pipepipe.extractor.exceptions.ReCaptchaException
import dev.maxrave.pipepipe.extractor.stream.StreamInfo
import java.io.IOException
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody

object PipePipeStreamResolver {
    private const val TAG = "PipePipeResolver"
    private val lock = Any()

    init {
        NewPipe.init(PipePipeDownloader())
    }

    fun resolve(videoId: String): Map<Int, String> =
        synchronized(lock) {
            runCatching {
                // Authentication makes PipePipe request SABR-only streams. The authenticated
                // Innertube response is used for entitlement; extraction stays anonymous.
                ServiceList.YouTube.tokens = ""
                val info =
                    StreamInfo.getInfo(
                        ServiceList.YouTube,
                        "https://music.youtube.com/watch?v=$videoId",
                    )
                (info.audioStreams + info.videoStreams + info.videoOnlyStreams)
                    .mapNotNull { stream ->
                        val itag = stream.itagItem?.id ?: return@mapNotNull null
                        stream.content.takeIf(String::isNotBlank)?.let { itag to it }
                    }.toMap()
            }.onFailure { error ->
                Log.w(TAG, "Unable to extract streams for $videoId", error)
            }.getOrDefault(emptyMap())
        }
}

private class PipePipeDownloader : Downloader() {
    private val client = OkHttpClient()

    @Throws(IOException::class, ReCaptchaException::class)
    override fun execute(request: Request): Response {
        val response = client.newCall(request.toOkHttpRequest()).execute()
        if (response.code == 429) {
            response.close()
            throw ReCaptchaException("reCaptcha challenge requested", request.url())
        }
        return response.toPipePipeResponse()
    }

    @Throws(IOException::class, ReCaptchaException::class)
    override fun executeAsync(
        request: Request,
        callback: AsyncCallback?,
    ): CancellableCall {
        val call = client.newCall(request.toOkHttpRequest())
        val cancellable = CancellableCall(call)
        call.enqueue(
            object : okhttp3.Callback {
                override fun onFailure(
                    call: okhttp3.Call,
                    e: IOException,
                ) {
                    cancellable.setFinished()
                    callback?.onError(e)
                }

                override fun onResponse(
                    call: okhttp3.Call,
                    response: okhttp3.Response,
                ) {
                    try {
                        if (response.code == 429) {
                            response.close()
                            callback?.onError(ReCaptchaException("reCaptcha challenge requested", request.url()))
                        } else {
                            callback?.onSuccess(response.toPipePipeResponse())
                        }
                    } catch (error: Exception) {
                        callback?.onError(error)
                    } finally {
                        cancellable.setFinished()
                    }
                }
            },
        )
        return cancellable
    }

    private fun Request.toOkHttpRequest(): okhttp3.Request {
        val builder =
            okhttp3.Request
                .Builder()
                .url(url())
                .method(httpMethod(), dataToSend()?.toRequestBody())
                .header("User-Agent", YtmRepository.USER_AGENT)

        headers().forEach { (name, values) ->
            builder.removeHeader(name)
            values.forEach { value -> builder.addHeader(name, value) }
        }
        return builder.build()
    }

    private fun okhttp3.Response.toPipePipeResponse(): Response {
        val bytes = body.bytes()
        return Response(
            code,
            message,
            headers.toMultimap(),
            bytes.toString(Charsets.UTF_8),
            bytes,
            request.url.toString(),
        )
    }
}
