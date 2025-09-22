import 'dart:typed_data';
import 'dart:html' as html;
import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../storage/secure_storage.dart';
import '../encryption/encryption_service.dart';

/// Encrypted image cache service for secure thumbnail storage
class EncryptedImageCache {
  static const String _cachePrefix = 'encrypted_image_cache_';
  static const String _metadataPrefix = 'image_cache_metadata_';
  static const int _maxCacheSize = 50 * 1024 * 1024; // 50MB cache limit
  static const int _maxCacheEntries = 100; // Maximum number of cached images
  
  static final EncryptedImageCache _instance = EncryptedImageCache._internal();
  factory EncryptedImageCache() => _instance;
  EncryptedImageCache._internal();

  final SecureStorage _storage = SecureStorage();
  final Map<String, String> _memoryCache = {}; // In-memory cache for blob URLs
  final Map<String, CacheMetadata> _metadataCache = {};

  /// Initialize the cache and load metadata
  Future<void> initialize() async {
    await _loadCacheMetadata();
    await _cleanupExpiredEntries();
  }

  /// Get cached image as blob URL, or null if not cached
  Future<String?> getCachedImage(String fileId) async {
    try {
      // Check memory cache first
      if (_memoryCache.containsKey(fileId)) {
        return _memoryCache[fileId];
      }

      // Check if we have cached data
      final cacheKey = _getCacheKey(fileId);
      final encryptedData = await _storage.read(cacheKey);
      
      if (encryptedData == null) {
        return null;
      }

      // Get metadata
      final metadata = _metadataCache[fileId];
      if (metadata == null || _isExpired(metadata)) {
        await _removeCacheEntry(fileId);
        return null;
      }

      // Decrypt the cached image data
      final imageBytes = await _decryptCacheData(encryptedData);
      if (imageBytes == null) {
        await _removeCacheEntry(fileId);
        return null;
      }

      // Create blob URL and cache in memory
      final blob = html.Blob([imageBytes], metadata.mimeType);
      final blobUrl = html.Url.createObjectUrl(blob);
      _memoryCache[fileId] = blobUrl;

      return blobUrl;
    } catch (e) {
      // If any error occurs, remove the corrupted cache entry
      await _removeCacheEntry(fileId);
      return null;
    }
  }

  /// Cache an image with encryption
  Future<void> cacheImage(
    String fileId,
    Uint8List imageBytes,
    String mimeType, {
    Duration? ttl,
  }) async {
    try {
      final cacheDuration = ttl ?? const Duration(hours: 24);
      final expiresAt = DateTime.now().add(cacheDuration);

      // Check cache size limits before adding
      await _ensureCacheSize();

      // Encrypt the image data
      final encryptedData = await _encryptCacheData(imageBytes);
      if (encryptedData == null) {
        return;
      }

      // Store encrypted data
      final cacheKey = _getCacheKey(fileId);
      await _storage.write(cacheKey, encryptedData);

      // Store metadata
      final metadata = CacheMetadata(
        fileId: fileId,
        mimeType: mimeType,
        size: imageBytes.length,
        cachedAt: DateTime.now(),
        expiresAt: expiresAt,
      );
      
      await _storeCacheMetadata(fileId, metadata);
      _metadataCache[fileId] = metadata;

      // Create blob URL and cache in memory
      final blob = html.Blob([imageBytes], mimeType);
      final blobUrl = html.Url.createObjectUrl(blob);
      _memoryCache[fileId] = blobUrl;

    } catch (e) {
      // If caching fails, continue without caching
    }
  }

  /// Remove a specific cache entry
  Future<void> removeCacheEntry(String fileId) async {
    await _removeCacheEntry(fileId);
  }

  /// Clear all cached images
  Future<void> clearCache() async {
    try {
      // Clear memory cache and revoke blob URLs
      for (final blobUrl in _memoryCache.values) {
        html.Url.revokeObjectUrl(blobUrl);
      }
      _memoryCache.clear();

      // Clear storage cache
      for (final fileId in _metadataCache.keys) {
        final cacheKey = _getCacheKey(fileId);
        await _storage.delete(cacheKey);
        await _storage.delete(_getMetadataKey(fileId));
      }

      _metadataCache.clear();
    } catch (e) {
      // Error clearing cache
    }
  }

  /// Get cache statistics
  Future<CacheStats> getCacheStats() async {
    await _loadCacheMetadata();
    
    int totalSize = 0;
    int validEntries = 0;
    int expiredEntries = 0;

    for (final metadata in _metadataCache.values) {
      if (_isExpired(metadata)) {
        expiredEntries++;
      } else {
        validEntries++;
        totalSize += metadata.size;
      }
    }

    return CacheStats(
      totalEntries: _metadataCache.length,
      validEntries: validEntries,
      expiredEntries: expiredEntries,
      totalSize: totalSize,
      memoryEntries: _memoryCache.length,
    );
  }

  /// Clean up expired cache entries
  Future<void> cleanupExpiredEntries() async {
    await _cleanupExpiredEntries();
  }

  // Private methods

  String _getCacheKey(String fileId) => '$_cachePrefix$fileId';
  String _getMetadataKey(String fileId) => '$_metadataPrefix$fileId';

  Future<void> _loadCacheMetadata() async {
    try {
      final allKeys = await _storage.getAllKeys();
      
      for (final key in allKeys) {
        if (key.startsWith(_metadataPrefix)) {
          final fileId = key.substring(_metadataPrefix.length);
          final metadataJson = await _storage.read(key);
          
          if (metadataJson != null) {
            try {
              final metadata = CacheMetadata.fromJson(jsonDecode(metadataJson));
              _metadataCache[fileId] = metadata;
            } catch (e) {
              // Remove corrupted metadata
              await _storage.delete(key);
            }
          }
        }
      }
    } catch (e) {
      // Error loading cache metadata
    }
  }

  Future<void> _storeCacheMetadata(String fileId, CacheMetadata metadata) async {
    final metadataKey = _getMetadataKey(fileId);
    final metadataJson = jsonEncode(metadata.toJson());
    await _storage.write(metadataKey, metadataJson);
  }

  Future<void> _removeCacheEntry(String fileId) async {
    try {
      // Revoke blob URL if exists
      final blobUrl = _memoryCache.remove(fileId);
      if (blobUrl != null) {
        html.Url.revokeObjectUrl(blobUrl);
      }

      // Remove from storage
      final cacheKey = _getCacheKey(fileId);
      final metadataKey = _getMetadataKey(fileId);
      
      await _storage.delete(cacheKey);
      await _storage.delete(metadataKey);
      
      _metadataCache.remove(fileId);
    } catch (e) {
      // Error removing cache entry
    }
  }

  Future<void> _cleanupExpiredEntries() async {
    final expiredFileIds = <String>[];
    
    for (final entry in _metadataCache.entries) {
      if (_isExpired(entry.value)) {
        expiredFileIds.add(entry.key);
      }
    }

    for (final fileId in expiredFileIds) {
      await _removeCacheEntry(fileId);
    }
  }

  Future<void> _ensureCacheSize() async {
    // Check if we're over the entry limit
    if (_metadataCache.length >= _maxCacheEntries) {
      await _evictOldestEntries(_metadataCache.length - _maxCacheEntries + 10);
    }

    // Check total cache size
    int totalSize = 0;
    for (final metadata in _metadataCache.values) {
      totalSize += metadata.size;
    }

    if (totalSize > _maxCacheSize) {
      await _evictLargestEntries(totalSize - _maxCacheSize);
    }
  }

  Future<void> _evictOldestEntries(int count) async {
    final sortedEntries = _metadataCache.entries.toList();
    sortedEntries.sort((a, b) => a.value.cachedAt.compareTo(b.value.cachedAt));

    for (int i = 0; i < count && i < sortedEntries.length; i++) {
      await _removeCacheEntry(sortedEntries[i].key);
    }
  }

  Future<void> _evictLargestEntries(int targetBytes) async {
    final sortedEntries = _metadataCache.entries.toList();
    sortedEntries.sort((a, b) => b.value.size.compareTo(a.value.size));

    int removedBytes = 0;
    int index = 0;

    while (removedBytes < targetBytes && index < sortedEntries.length) {
      final entry = sortedEntries[index];
      removedBytes += entry.value.size;
      await _removeCacheEntry(entry.key);
      index++;
    }
  }

  bool _isExpired(CacheMetadata metadata) {
    return DateTime.now().isAfter(metadata.expiresAt);
  }

  Future<String?> _encryptCacheData(Uint8List data) async {
    try {
      // Use a consistent cache encryption key
      final keyMaterial = 'quickuploader_image_cache_key_v1';
      final keyBytes = utf8.encode(keyMaterial);
      final keyHash = sha256.convert(keyBytes).toString();

      // Use a simplified encryption for cache (not as strong as file encryption)
      final encryptedBytes = EncryptionService.encryptBytes(data, keyHash);
      return base64Encode(encryptedBytes);
    } catch (e) {
      // Error encrypting cache data
      return null;
    }
  }

  Future<Uint8List?> _decryptCacheData(String encryptedData) async {
    try {
      final encryptedBytes = base64Decode(encryptedData);
      
      // Use the same consistent key for decryption
      final keyMaterial = 'quickuploader_image_cache_key_v1';
      final keyBytes = utf8.encode(keyMaterial);
      final keyHash = sha256.convert(keyBytes).toString();

      return EncryptionService.decryptBytes(encryptedBytes, keyHash);
    } catch (e) {
      // Error decrypting cache data
      return null;
    }
  }
}

/// Metadata for cached images
class CacheMetadata {
  final String fileId;
  final String mimeType;
  final int size;
  final DateTime cachedAt;
  final DateTime expiresAt;

  CacheMetadata({
    required this.fileId,
    required this.mimeType,
    required this.size,
    required this.cachedAt,
    required this.expiresAt,
  });

  Map<String, dynamic> toJson() => {
    'fileId': fileId,
    'mimeType': mimeType,
    'size': size,
    'cachedAt': cachedAt.toIso8601String(),
    'expiresAt': expiresAt.toIso8601String(),
  };

  factory CacheMetadata.fromJson(Map<String, dynamic> json) => CacheMetadata(
    fileId: json['fileId'],
    mimeType: json['mimeType'],
    size: json['size'],
    cachedAt: DateTime.parse(json['cachedAt']),
    expiresAt: DateTime.parse(json['expiresAt']),
  );
}

/// Cache statistics
class CacheStats {
  final int totalEntries;
  final int validEntries;
  final int expiredEntries;
  final int totalSize;
  final int memoryEntries;

  CacheStats({
    required this.totalEntries,
    required this.validEntries,
    required this.expiredEntries,
    required this.totalSize,
    required this.memoryEntries,
  });

  String get formattedSize {
    if (totalSize < 1024) return '${totalSize}B';
    if (totalSize < 1024 * 1024) return '${(totalSize / 1024).toStringAsFixed(1)}KB';
    return '${(totalSize / (1024 * 1024)).toStringAsFixed(1)}MB';
  }
}