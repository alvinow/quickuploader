import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:typed_data';
import '../../../core/cache/encrypted_image_cache.dart';
import '../services/unified_file_service.dart';
import '../models/file_model.dart';

/// A widget that displays cached encrypted images with automatic caching
class CachedEncryptedImage extends StatefulWidget {
  final FileItem file;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? errorWidget;
  final Widget? loadingWidget;
  final Duration cacheDuration;

  const CachedEncryptedImage({
    Key? key,
    required this.file,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.errorWidget,
    this.loadingWidget,
    this.cacheDuration = const Duration(hours: 24),
  }) : super(key: key);

  @override
  State<CachedEncryptedImage> createState() => _CachedEncryptedImageState();
}

class _CachedEncryptedImageState extends State<CachedEncryptedImage> {
  final EncryptedImageCache _cache = EncryptedImageCache();
  String? _imageUrl;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void didUpdateWidget(CachedEncryptedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.id != widget.file.id) {
      _loadImage();
    }
  }

  @override
  void dispose() {
    // Don't revoke the URL here as it might be used elsewhere
    // The cache manager handles URL lifecycle
    super.dispose();
  }

  Future<void> _loadImage() async {
    // Support both images and PDFs
    if (!((widget.file.isImage && widget.file.supportsImagePreview) || widget.file.isPdf)) {
      setState(() {
        _error = 'File does not support image preview';
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _imageUrl = null;
    });

    try {
      // Initialize cache if not already done
      await _cache.initialize();

      // Try to get from cache first (this should be instant if preloaded)
      String cacheKey = widget.file.id;
      if (widget.file.isPdf) {
        cacheKey = '${widget.file.id}_pdf_thumb';
      }
      
      final cachedUrl = await _cache.getCachedImage(cacheKey);
      if (cachedUrl != null && mounted) {
        setState(() {
          _imageUrl = cachedUrl;
          _isLoading = false;
        });
        return;
      }

      // If not cached, download and cache the image
      // This should rarely happen now with preloading
      await _downloadAndCacheImage();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load image: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _downloadAndCacheImage() async {
    try {
      final fileService = UnifiedFileService();
      
      // For PDF files, get thumbnail from the thumbnail endpoint
      if (widget.file.isPdf) {
        await _downloadAndCachePdfThumbnail();
        return;
      }
      
      // Download the image bytes for regular images
      final imageBytes = await fileService.downloadFileBytes(widget.file.id);
      
      if (!mounted) return;

      // Cache the image with encryption
      await _cache.cacheImage(
        widget.file.id,
        imageBytes,
        widget.file.mimeType,
        ttl: widget.cacheDuration,
      );

      // Get the cached URL (this will create a blob URL)
      final cachedUrl = await _cache.getCachedImage(widget.file.id);
      
      if (mounted && cachedUrl != null) {
        setState(() {
          _imageUrl = cachedUrl;
          _isLoading = false;
        });
      } else if (mounted) {
        setState(() {
          _error = 'Failed to create image URL';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to download image: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _downloadAndCachePdfThumbnail() async {
    try {
      final fileService = UnifiedFileService();
      
      // Get PDF thumbnail from the backend
      final thumbnailBytes = await fileService.getPdfThumbnail(
        widget.file.id,
        width: widget.width?.toInt() ?? 300,
        height: widget.height?.toInt() ?? 400,
      );
      
      if (!mounted) return;

      // Cache the thumbnail with encryption (use PNG mime type for thumbnails)
      await _cache.cacheImage(
        '${widget.file.id}_pdf_thumb',
        thumbnailBytes,
        'image/png',
        ttl: widget.cacheDuration,
      );

      // Get the cached URL
      final cachedUrl = await _cache.getCachedImage('${widget.file.id}_pdf_thumb');
      
      if (mounted && cachedUrl != null) {
        setState(() {
          _imageUrl = cachedUrl;
          _isLoading = false;
        });
      } else if (mounted) {
        setState(() {
          _error = 'Failed to create PDF thumbnail URL';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to download PDF thumbnail: $e';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return _buildLoadingWidget();
    }

    if (_error != null || _imageUrl == null) {
      return _buildErrorWidget();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        _imageUrl!,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        errorBuilder: (context, error, stackTrace) {
          return _buildErrorWidget();
        },
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return _buildLoadingWidget();
        },
      ),
    );
  }

  Widget _buildLoadingWidget() {
    return widget.loadingWidget ??
        Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Center(
            child: CircularProgressIndicator(),
          ),
        );
  }

  Widget _buildErrorWidget() {
    return widget.errorWidget ??
        Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.errorContainer.withOpacity(0.3),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            Icons.broken_image,
            size: 48,
            color: Theme.of(context).colorScheme.error,
          ),
        );
  }
}

/// A simple image thumbnail widget with caching
class ImageThumbnail extends StatelessWidget {
  final FileItem file;
  final double size;

  const ImageThumbnail({
    Key? key,
    required this.file,
    this.size = 80,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return CachedEncryptedImage(
      file: file,
      width: size,
      height: size,
      fit: BoxFit.cover,
      loadingWidget: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      errorWidget: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.errorContainer.withOpacity(0.3),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.broken_image,
          size: size * 0.6,
          color: Theme.of(context).colorScheme.error,
        ),
      ),
    );
  }
}

/// Cache management widget for debugging and maintenance
class CacheManagementWidget extends StatefulWidget {
  const CacheManagementWidget({Key? key}) : super(key: key);

  @override
  State<CacheManagementWidget> createState() => _CacheManagementWidgetState();
}

class _CacheManagementWidgetState extends State<CacheManagementWidget> {
  final EncryptedImageCache _cache = EncryptedImageCache();
  CacheStats? _stats;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() => _isLoading = true);
    try {
      final stats = await _cache.getCacheStats();
      if (mounted) {
        setState(() {
          _stats = stats;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _clearCache() async {
    setState(() => _isLoading = true);
    try {
      await _cache.clearCache();
      await _loadStats();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cache cleared successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to clear cache: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _cleanupExpired() async {
    setState(() => _isLoading = true);
    try {
      await _cache.cleanupExpiredEntries();
      await _loadStats();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Expired entries cleaned up'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to cleanup: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final stats = _stats;
    if (stats == null) {
      return const Center(child: Text('Failed to load cache stats'));
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Image Cache Statistics',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            _buildStatRow('Total Entries', stats.totalEntries.toString()),
            _buildStatRow('Valid Entries', stats.validEntries.toString()),
            _buildStatRow('Expired Entries', stats.expiredEntries.toString()),
            _buildStatRow('Memory Entries', stats.memoryEntries.toString()),
            _buildStatRow('Total Size', stats.formattedSize),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton(
                  onPressed: _cleanupExpired,
                  child: const Text('Cleanup Expired'),
                ),
                ElevatedButton(
                  onPressed: _clearCache,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
                  child: const Text('Clear All'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
        ],
      ),
    );
  }
}