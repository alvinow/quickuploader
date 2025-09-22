// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'file_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

FileItem _$FileItemFromJson(Map<String, dynamic> json) => FileItem(
      id: json['id'] as String,
      originalName: json['originalName'] as String,
      fileName: json['fileName'] as String,
      mimeType: json['mimeType'] as String,
      size: (json['size'] as num).toInt(),
      checksum: json['checksum'] as String,
      uploadedAt: DateTime.parse(json['uploadedAt'] as String),
      metadata: json['metadata'] as Map<String, dynamic>?,
      isStarred: json['isStarred'] as bool? ?? false,
      isTrashed: json['isTrashed'] as bool? ?? false,
      trashedAt: json['trashedAt'] == null
          ? null
          : DateTime.parse(json['trashedAt'] as String),
      isEncrypted: json['isEncrypted'] as bool? ?? false,
      encryptionMetadata: json['encryptionMetadata'] as Map<String, dynamic>?,
    );

Map<String, dynamic> _$FileItemToJson(FileItem instance) => <String, dynamic>{
      'id': instance.id,
      'originalName': instance.originalName,
      'fileName': instance.fileName,
      'mimeType': instance.mimeType,
      'size': instance.size,
      'checksum': instance.checksum,
      'uploadedAt': instance.uploadedAt.toIso8601String(),
      'metadata': instance.metadata,
      'isStarred': instance.isStarred,
      'isTrashed': instance.isTrashed,
      'trashedAt': instance.trashedAt?.toIso8601String(),
      'isEncrypted': instance.isEncrypted,
      'encryptionMetadata': instance.encryptionMetadata,
    };

UploadResponse _$UploadResponseFromJson(Map<String, dynamic> json) =>
    UploadResponse(
      id: json['id'] as String,
      originalName: json['originalName'] as String,
      fileName: json['fileName'] as String,
      mimeType: json['mimeType'] as String,
      size: (json['size'] as num).toInt(),
      checksum: json['checksum'] as String,
      uploadedAt: DateTime.parse(json['uploadedAt'] as String),
    );

Map<String, dynamic> _$UploadResponseToJson(UploadResponse instance) =>
    <String, dynamic>{
      'id': instance.id,
      'originalName': instance.originalName,
      'fileName': instance.fileName,
      'mimeType': instance.mimeType,
      'size': instance.size,
      'checksum': instance.checksum,
      'uploadedAt': instance.uploadedAt.toIso8601String(),
    };
