import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import 'dart:html' as html;
import 'dart:typed_data';
import 'dart:convert';
import 'dart:ui' as ui;
import '../models/file_model.dart';
import '../providers/file_provider.dart';
import '../../../core/storage/secure_storage.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/constants/app_constants.dart';
import 'simple_native_pdf_viewer.dart';

class FilePreviewDialog extends StatefulWidget {
  final FileItem file;

  const FilePreviewDialog({Key? key, required this.file}) : super(key: key);

  @override
  State<FilePreviewDialog> createState() => _FilePreviewDialogState();
}

class _FilePreviewDialogState extends State<FilePreviewDialog> {
  String? downloadUrl;
  bool isLoading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  Future<void> _loadPreview() async {
    try {
      setState(() {
        isLoading = true;
        error = null;
      });

      final fileProvider = context.read<FileProvider>();
      final url = await fileProvider.getPreviewUrl(widget.file.id);
      
      if (url != null) {
        setState(() {
          downloadUrl = url;
        });
      } else {
        setState(() {
          error = 'Failed to get preview URL';
        });
      }
    } catch (e) {
      setState(() {
        error = 'Failed to load preview: $e';
      });
    } finally {
      setState(() {
        isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.9,
        height: MediaQuery.of(context).size.height * 0.9,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _buildPreviewContent(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
      ),
      child: Row(
        children: [
          Icon(
            _getFileIcon(),
            color: _getFileColor(),
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.file.originalName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${widget.file.formattedSize} • ${widget.file.mimeType}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Download',
            onPressed: _downloadFile,
          ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewContent() {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (error != null || downloadUrl == null) {
      return _buildErrorView();
    }

    // Check if the file type is supported for preview
    if (widget.file.isImage) {
      return _buildImagePreview();
    } else if (widget.file.supportsVideoPreview) {
      return _buildVideoPreview();
    } else if (widget.file.isPdf) {
      return _buildPdfPreview();
    } else {
      return _buildUnsupportedPreview();
    }
  }

  Widget _buildErrorView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 16),
          Text(
            'Preview not available',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            error ?? 'Unable to load file preview',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _downloadFile,
            icon: const Icon(Icons.download),
            label: const Text('Download File'),
          ),
        ],
      ),
    );
  }

  Widget _buildImagePreview() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.all(16),
      child: InteractiveViewer(
        minScale: 0.1,
        maxScale: 5.0,
        child: Center(
          child: _buildAuthenticatedImage(),
        ),
      ),
    );
  }

  Widget _buildAuthenticatedImage() {
    return FutureBuilder<String>(
      future: _getAuthenticatedImageBlobUrl(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const CircularProgressIndicator();
        }
        
        if (snapshot.hasError) {
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.broken_image,
                size: 64,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                'Failed to load image',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                snapshot.error.toString(),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          );
        }

        if (snapshot.hasData) {
          return Image.network(
            snapshot.data!,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Center(
                child: CircularProgressIndicator(
                  value: loadingProgress.expectedTotalBytes != null
                      ? loadingProgress.cumulativeBytesLoaded /
                          loadingProgress.expectedTotalBytes!
                      : null,
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.broken_image,
                    size: 64,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Failed to load image',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Image format may not be supported',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                    textAlign: TextAlign.center,
                  ),
                ],
              );
            },
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  Widget _buildVideoPreview() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.all(16),
      child: Center(
        child: _buildVideoPlayer(),
      ),
    );
  }

  Widget _buildVideoPlayer() {
    return FutureBuilder<String>(
      future: _getAuthenticatedStreamingUrl(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Loading video...'),
            ],
          );
        }
        
        if (snapshot.hasError) {
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 64,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                'Failed to load video',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                snapshot.error.toString(),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          );
        }

        if (snapshot.hasData) {
          return Container(
            constraints: const BoxConstraints(
              maxWidth: 800,
              maxHeight: 600,
            ),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: _buildHtmlVideoElement(snapshot.data!),
                ),
              ),
            ),
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  Widget _buildHtmlVideoElement(String videoUrl) {
    // Create a unique ID for the video element with timestamp to avoid conflicts 
    final videoId = 'video-${widget.file.id}-${DateTime.now().millisecondsSinceEpoch}';
    
    // Register the HTML view factory for the video element
    try {
      // ignore: undefined_prefixed_name
      ui.platformViewRegistry.registerViewFactory(videoId, (int viewId) {
        final videoElement = html.VideoElement()
          ..src = videoUrl
          ..controls = true
          ..autoplay = false
          ..preload = 'metadata'
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.objectFit = 'contain'
          ..style.borderRadius = '8px'
          ..style.backgroundColor = 'black';
        
        return videoElement;
      });
    } catch (e) {
      // Handle registration conflicts gracefully
    }

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: HtmlElementView(viewType: videoId),
      ),
    );
  }

  Widget _buildPdfPreview() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.all(16),
      child: _buildNativePdfViewer(),
    );
  }


  Widget _buildNativePdfViewer() {
    return FutureBuilder<Uint8List>(
      future: _getAuthenticatedPdfBytes(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Loading PDF...'),
              ],
            ),
          );
        }
        
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 64,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  'Failed to load PDF',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  snapshot.error.toString(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _openPdfInNewTab,
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Open in New Tab'),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: _downloadFile,
                      icon: const Icon(Icons.download),
                      label: const Text('Download'),
                    ),
                  ],
                ),
              ],
            ),
          );
        }

        if (snapshot.hasData) {
          return SimpleNativePdfViewer(
            pdfBytes: snapshot.data!,
            fileName: widget.file.originalName,
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  Future<Uint8List> _getAuthenticatedPdfBytes() async {
    try {
      final token = await SecureStorage.getToken();
      if (token == null) {
        throw Exception('No authentication token available');
      }

      final dioClient = DioClient.instance;
      final response = await dioClient.dio.get(
        '/upload/${widget.file.id}/download',
        options: Options(
          responseType: ResponseType.bytes,
          headers: {
            'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        return Uint8List.fromList(response.data);
      } else {
        throw Exception('Failed to download PDF: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Failed to load PDF: $e');
    }
  }

  Widget _buildUnsupportedPreview() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _getFileIcon(),
            size: 96,
            color: _getFileColor(),
          ),
          const SizedBox(height: 24),
          Text(
            'Preview not available',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'This file type is not supported for preview',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            widget.file.mimeType,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontFamily: 'monospace',
                ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _downloadFile,
            icon: const Icon(Icons.download),
            label: const Text('Download File'),
          ),
        ],
      ),
    );
  }

  Future<String> _getAuthenticatedImageBlobUrl() async {
    try {
      final token = await SecureStorage.getToken();
      if (token == null) {
        throw Exception('No authentication token available');
      }

      final dioClient = DioClient.instance;
      final response = await dioClient.dio.get(
        '/upload/${widget.file.id}/download',
        options: Options(
          responseType: ResponseType.bytes,
          headers: {
            'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        final bytes = Uint8List.fromList(response.data);
        final blob = html.Blob([bytes], widget.file.mimeType);
        final url = html.Url.createObjectUrlFromBlob(blob);
        return url;
      } else {
        throw Exception('Failed to download image: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Failed to load image: $e');
    }
  }

  String _getStreamingUrl() {
    return '${AppConstants.baseUrl}/upload/${widget.file.id}/stream';
  }

  Future<String> _getAuthenticatedToken() async {
    final token = await SecureStorage.getToken();
    if (token == null) {
      throw Exception('No authentication token available');
    }
    return token;
  }

  Future<String> _getAuthenticatedStreamingUrl() async {
    try {
      final fileProvider = context.read<FileProvider>();
      final streamingUrl = await fileProvider.getStreamingUrl(widget.file.id);
      
      if (streamingUrl != null) {
        return streamingUrl;
      } else {
        throw Exception('Failed to get streaming URL');
      }
    } catch (e) {
      throw Exception('Failed to get streaming URL: $e');
    }
  }

  void _openVideoInNewTab(String videoUrl) {
    html.window.open(videoUrl, '_blank');
  }

  IconData _getFileIcon() {
    if (widget.file.isImage) {
      return Icons.image;
    } else if (widget.file.isVideo) {
      return Icons.video_file;
    } else if (widget.file.isPdf) {
      return Icons.picture_as_pdf;
    } else if (widget.file.isText) {
      return Icons.text_snippet;
    } else {
      return Icons.insert_drive_file;
    }
  }

  Color _getFileColor() {
    if (widget.file.isImage) {
      return Colors.blue;
    } else if (widget.file.isVideo) {
      return Colors.red;
    } else if (widget.file.isPdf) {
      return Colors.red.shade700;
    } else if (widget.file.isText) {
      return Colors.green;
    } else {
      return Theme.of(context).colorScheme.primary;
    }
  }

  Future<void> _downloadFile() async {
    if (downloadUrl != null) {
      final uri = Uri.parse(downloadUrl!);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not open download link'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _openPdfInNewTab() async {
    if (downloadUrl != null) {
      html.window.open(downloadUrl!, '_blank');
    }
  }
}