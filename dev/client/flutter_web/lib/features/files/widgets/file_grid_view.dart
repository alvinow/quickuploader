import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:responsive_framework/responsive_framework.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:html' as html;
import '../providers/file_provider.dart';
import '../models/file_model.dart';
import '../../../core/storage/secure_storage.dart';
import '../../upload/providers/upload_provider.dart';
import '../../upload/widgets/web_file_picker.dart';
import 'file_preview_dialog.dart';
import 'cached_encrypted_image.dart';
import '../../sharing/widgets/share_link_generator.dart';
import '../../sharing/widgets/permission_management_dialog.dart';

class FileGridView extends StatelessWidget {
  const FileGridView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Consumer<FileProvider>(
      builder: (context, fileProvider, child) {
        if (fileProvider.isLoading) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        if (fileProvider.error != null) {
          return _buildErrorState(context, fileProvider);
        }

        if (!fileProvider.hasFiles) {
          return _buildEmptyState(context);
        }

        return _buildGridView(context, fileProvider.files);
      },
    );
  }

  Widget _buildErrorState(BuildContext context, FileProvider fileProvider) {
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
            'Error loading files',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            fileProvider.error!,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => fileProvider.refreshFiles(),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
              borderRadius: BorderRadius.circular(60),
            ),
            child: Icon(
              Icons.folder_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'No files yet',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Upload your first file to get started',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 24),
          WebFilePicker(
            child: ElevatedButton.icon(
              onPressed: () {}, // Empty function, actual handling in WebFilePicker
              icon: const Icon(Icons.upload_file),
              label: const Text('Upload Files'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGridView(BuildContext context, List<FileItem> files) {
    final isMobile = ResponsiveBreakpoints.of(context).isMobile;
    final crossAxisCount = isMobile ? 2 : (ResponsiveBreakpoints.of(context).isTablet ? 3 : 4);
    
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.75,
      ),
      itemCount: files.length,
      itemBuilder: (context, index) {
        final file = files[index];
        return FileGridCard(file: file);
      },
    );
  }
}

class FileGridCard extends StatefulWidget {
  final FileItem file;

  const FileGridCard({Key? key, required this.file}) : super(key: key);

  @override
  State<FileGridCard> createState() => _FileGridCardState();
}

class _FileGridCardState extends State<FileGridCard> {
  bool _isHovered = false;
  bool _isSelected = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: () {
          if (widget.file.supportsPreview) {
            _showPreview();
          } else {
            setState(() => _isSelected = !_isSelected);
          }
        },
        onDoubleTap: () => _previewOrDownloadFile(context, widget.file),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: _isSelected
                ? Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3)
                : Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _isSelected
                  ? Theme.of(context).colorScheme.primary
                  : (_isHovered
                      ? Theme.of(context).colorScheme.outline.withOpacity(0.5)
                      : Theme.of(context).colorScheme.outline.withOpacity(0.2)),
              width: _isSelected ? 2 : 1,
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: Theme.of(context).shadowColor.withOpacity(0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // File thumbnail/icon area
              Expanded(
                flex: 3,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: _getFileColor(widget.file).withOpacity(0.1),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(12),
                      topRight: Radius.circular(12),
                    ),
                  ),
                  child: Stack(
                    children: [
                      Center(
                        child: _buildFileIcon(),
                      ),
                      if (_isHovered || _isSelected)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surface.withOpacity(0.9),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                Icons.more_vert,
                                size: 18,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                              itemBuilder: (context) {
                                return [
                                if (widget.file.supportsPreview)
                                  PopupMenuItem<String>(
                                    value: 'preview',
                                    child: const Row(
                                      children: [
                                        Icon(Icons.visibility, size: 18),
                                        SizedBox(width: 8),
                                        Text('Preview'),
                                      ],
                                    ),
                                  ),
                                PopupMenuItem<String>(
                                  value: 'download',
                                  child: const Row(
                                    children: [
                                      Icon(Icons.download, size: 18),
                                      SizedBox(width: 8),
                                      Text('Download'),
                                    ],
                                  ),
                                ),
                                PopupMenuItem<String>(
                                  value: 'rename',
                                  child: const Row(
                                    children: [
                                      Icon(Icons.edit, size: 18),
                                      SizedBox(width: 8),
                                      Text('Rename'),
                                    ],
                                  ),
                                ),
                                PopupMenuItem<String>(
                                  value: 'star',
                                  child: Row(
                                    children: [
                                      Icon(
                                        widget.file.isStarred ? Icons.star : Icons.star_border, 
                                        size: 18,
                                        color: widget.file.isStarred ? Colors.amber : null,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(widget.file.isStarred ? 'Remove from starred' : 'Add to starred'),
                                    ],
                                  ),
                                ),
                                const PopupMenuDivider(),
                                PopupMenuItem<String>(
                                  value: 'share',
                                  child: const Row(
                                    children: [
                                      Icon(Icons.share, size: 18),
                                      SizedBox(width: 8),
                                      Text('Share'),
                                    ],
                                  ),
                                ),
                                PopupMenuItem<String>(
                                  value: 'link',
                                  child: const Row(
                                    children: [
                                      Icon(Icons.link, size: 18),
                                      SizedBox(width: 8),
                                      Text('Get Link'),
                                    ],
                                  ),
                                ),
                                const PopupMenuDivider(),
                                PopupMenuItem<String>(
                                  value: 'delete',
                                  child: Row(
                                    children: [
                                      Icon(Icons.delete_outline, size: 18, color: Theme.of(context).colorScheme.error),
                                      const SizedBox(width: 8),
                                      Text('Move to trash', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                                    ],
                                  ),
                                ),
                              ];
                              },
                              onSelected: (value) {
                                _handleMenuAction(value);
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              // File info area
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.file.originalName,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatDate(widget.file.uploadedAt),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.file.formattedSize,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFileIcon() {
    Color color = _getFileColor(widget.file);

    // Show cached thumbnail for images and PDFs
    if ((widget.file.isImage && widget.file.supportsImagePreview) || widget.file.isPdf) {
      return ImageThumbnail(
        file: widget.file,
        size: 120,
      );
    }

    // Show generic icons for other file types
    IconData iconData;
    if (widget.file.isVideo) {
      iconData = Icons.video_file;
    } else if (widget.file.isText) {
      iconData = Icons.text_snippet;
    } else {
      iconData = Icons.insert_drive_file;
    }

    return Icon(
      iconData,
      size: 48,
      color: color,
    );
  }


  Color _getFileColor(FileItem file) {
    if (file.isImage) {
      return Colors.blue;
    } else if (file.isVideo) {
      return Colors.red;
    } else if (file.isPdf) {
      return Colors.red.shade700;
    } else if (file.isText) {
      return Colors.green;
    } else {
      return Theme.of(context).colorScheme.primary;
    }
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inDays > 0) {
      return '${difference.inDays} day${difference.inDays == 1 ? '' : 's'} ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} hour${difference.inHours == 1 ? '' : 's'} ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} minute${difference.inMinutes == 1 ? '' : 's'} ago';
    } else {
      return 'Just now';
    }
  }

  void _handleMenuAction(String action) {
    switch (action) {
      case 'preview':
        _showPreview();
        break;
      case 'download':
        _downloadFile(context, widget.file);
        break;
      case 'rename':
        _showRenameDialog();
        break;
      case 'star':
        _toggleStar();
        break;
      case 'share':
        _showShareDialog();
        break;
      case 'link':
        _showLinkGenerator();
        break;
      case 'delete':
        _showDeleteDialog();
        break;
    }
  }

  Future<void> _downloadFile(BuildContext context, FileItem file) async {
    try {
      final fileProvider = context.read<FileProvider>();
      
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Starting download...'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      
      // Use the authenticated download method
      final fileBytes = await fileProvider.fileService.downloadFileBytes(
        file.id,
        onProgress: (progress) {
          // Optional: Show download progress
        },
      );
      
      // Create a blob and trigger download
      final blob = html.Blob([fileBytes], file.mimeType);
      final url = html.Url.createObjectUrl(blob);
      
      // Create a download link and click it
      final anchor = html.AnchorElement(href: url)
        ..download = file.originalName
        ..style.display = 'none';
      
      html.document.body?.children.add(anchor);
      anchor.click();
      html.document.body?.children.remove(anchor);
      html.Url.revokeObjectUrl(url);
      
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Downloaded "${file.originalName}" successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Download failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showRenameDialog() {
    final controller = TextEditingController(text: widget.file.originalName);
    
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Rename File'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: 'File name',
              border: OutlineInputBorder(),
            ),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                final newName = controller.text.trim();
                if (newName.isEmpty || newName == widget.file.originalName) {
                  Navigator.of(context).pop();
                  return;
                }
                
                Navigator.of(context).pop();
                final success = await context.read<FileProvider>().renameFile(widget.file.id, newName);
                
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success 
                          ? 'File renamed successfully'
                          : 'Failed to rename file',
                      ),
                      backgroundColor: success ? Colors.green : Colors.red,
                    ),
                  );
                }
              },
              child: const Text('Rename'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _toggleStar() async {
    final success = await context.read<FileProvider>().toggleStarred(widget.file.id);
    
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success 
              ? (widget.file.isStarred ? 'Removed from starred' : 'Added to starred')
              : 'Failed to update file',
          ),
          backgroundColor: success ? Colors.green : Colors.red,
        ),
      );
    }
  }

  void _showDeleteDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Move to trash?'),
          content: Text('Are you sure you want to move "${widget.file.originalName}" to trash?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                final success = await context.read<FileProvider>().moveToTrash(widget.file.id);
                
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success 
                          ? 'File moved to trash'
                          : 'Failed to move file to trash',
                      ),
                      backgroundColor: success ? Colors.green : Colors.red,
                    ),
                  );
                }
              },
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text('Move to trash'),
            ),
          ],
        );
      },
    );
  }

  void _showPreview() {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return FilePreviewDialog(file: widget.file);
      },
    );
  }

  void _showShareDialog() {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return PermissionManagementDialog(
          fileId: widget.file.id,
          fileName: widget.file.originalName,
        );
      },
    );
  }

  void _showLinkGenerator() {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return ShareLinkGenerator(
          fileId: widget.file.id,
          fileName: widget.file.originalName,
        );
      },
    );
  }

  void _previewOrDownloadFile(BuildContext context, FileItem file) {
    if (file.supportsPreview) {
      _showPreview();
    } else {
      _downloadFile(context, file);
    }
  }
}