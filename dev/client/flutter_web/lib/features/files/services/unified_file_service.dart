import 'dart:typed_data';
import '../models/file_model.dart';
import 'file_service.dart';
import 'encrypted_file_service.dart';

class UnifiedFileService {
  final FileService _fileService = FileService();
  final EncryptedFileService _encryptedFileService = EncryptedFileService();

  Future<List<FileItem>> getUserFiles() async {
    return await _fileService.getUserFiles();
  }

  Future<FileItem> getFileById(String fileId) async {
    return await _fileService.getFileById(fileId);
  }

  Future<List<FileItem>> getStarredFiles() async {
    return await _fileService.getStarredFiles();
  }

  Future<List<FileItem>> getTrashedFiles() async {
    return await _fileService.getTrashedFiles();
  }

  Future<FileItem> renameFile(String fileId, String newName) async {
    return await _fileService.renameFile(fileId, newName);
  }

  Future<FileItem> toggleStarred(String fileId) async {
    return await _fileService.toggleStarred(fileId);
  }

  Future<FileItem> moveToTrash(String fileId) async {
    return await _fileService.moveToTrash(fileId);
  }

  Future<FileItem> restoreFromTrash(String fileId) async {
    return await _fileService.restoreFromTrash(fileId);
  }

  Future<void> deleteFile(String fileId) async {
    return await _fileService.deleteFile(fileId);
  }

  Future<String> getDownloadUrl(String fileId) async {
    return await _fileService.getDownloadUrl(fileId);
  }

  Future<String> getStreamingUrl(String fileId) async {
    return await _fileService.getStreamingUrl(fileId);
  }

  Future<void> downloadFile(String fileId, String fileName) async {
    return await _fileService.downloadFile(fileId, fileName);
  }

  /// Downloads file bytes (handles both encrypted and plaintext files)
  Future<Uint8List> downloadFileBytes(
    String fileId, {
    Function(double)? onProgress,
    String? customDecryptionPassword,
  }) async {
    return await _encryptedFileService.downloadFile(
      fileId,
      onProgress: onProgress,
      customDecryptionPassword: customDecryptionPassword,
    );
  }

  /// Gets a preview URL for the file (handles both encrypted and plaintext files)
  Future<String> getFilePreviewUrl(
    String fileId, {
    Function(double)? onProgress,
    String? customDecryptionPassword,
  }) async {
    return await _encryptedFileService.getPreviewUrl(
      fileId,
      onProgress: onProgress,
      customDecryptionPassword: customDecryptionPassword,
    );
  }

  /// Checks if a file can be decrypted with current settings
  Future<bool> canAccessFile(String fileId) async {
    return await _encryptedFileService.canDecryptFile(fileId);
  }

  /// Gets a PDF thumbnail from the backend
  Future<Uint8List> getPdfThumbnail(
    String fileId, {
    int width = 300,
    int height = 400,
    int page = 1,
    int quality = 80,
  }) async {
    return await _fileService.getPdfThumbnail(
      fileId,
      width: width,
      height: height,
      page: page,
      quality: quality,
    );
  }
}