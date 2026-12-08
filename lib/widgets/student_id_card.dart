import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/user_profile.dart';
import 'qr_pass_dialog.dart';
import '../l10n/l10n.dart';

class StudentIdCard extends StatefulWidget {
  final UserProfile user;
  final bool isGuest;

  const StudentIdCard({
    super.key,
    required this.user,
    this.isGuest = false,
  });

  @override
  State<StudentIdCard> createState() => _StudentIdCardState();
}

class _StudentIdCardState extends State<StudentIdCard> {
  bool _isExpanded = false;

  // The photo arrives as a data URI. Decoded once per photo: decoding in build()
  // redid the base64 work on every rebuild and handed Image.memory a new byte list
  // each time, so the image itself was decoded again as well.
  String? _decodedPhoto;
  Uint8List? _decodedBytes;

  Uint8List _photoBytes(String dataUri) {
    if (_decodedPhoto != dataUri || _decodedBytes == null) {
      final commaIndex = dataUri.indexOf(',');
      _decodedBytes = base64Decode(commaIndex != -1 ? dataUri.substring(commaIndex + 1) : dataUri);
      _decodedPhoto = dataUri;
    }
    return _decodedBytes!;
  }

  Color _statusColor(StudentStatusKind kind) {
    switch (kind) {
      case StudentStatusKind.studying:
        return const Color(0xFF10B981);
      case StudentStatusKind.academicLeave:
        return const Color(0xFFF59E0B);
      case StudentStatusKind.expelled:
        return const Color(0xFFEF4444);
      case StudentStatusKind.graduated:
      case StudentStatusKind.other:
        return const Color(0xFF38BDF8);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = widget.user;
    final statusColor = _statusColor(user.statusKind);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            theme.colorScheme.primary,
            theme.colorScheme.tertiary,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.primary.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () {
            setState(() {
              _isExpanded = !_isExpanded;
            });
          },
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Row: University Logo & Student Card Number
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.school_rounded, color: Colors.white, size: 16),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              tr('МГТУ им. Н.Э. Баумана'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: theme.colorScheme.onPrimary,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Card Number Badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                      ),
                      child: Text(
                        widget.isGuest
                            ? tr('ГОСТЬ')
                            : (user.cardNumber != null ? '№ ${user.cardNumber}' : tr('БИЛЕТ СТУДЕНТА')),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Middle: Avatar + Name + Group + Course/Semester
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Avatar / Initials / Student Photo
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.25),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: ClipOval(
                        child: _buildStudentPhoto(user),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.isGuest ? tr('Гостевой доступ') : user.fullName,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              // Group
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  user.groupTitle,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              // Course & Semester
                              if (!widget.isGuest)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    tr('{0} курс • {1} сем.', [user.course, user.semester]),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Speciality & Study Type Chips
                if (!widget.isGuest && user.specialityTitle != null) ...[
                  Text(
                    user.specialityTitle!,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.95),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 10),
                ],

                // Status Bar (Обучается / В академическом отпуске + Основа обучения)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          // Status Badge
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: statusColor.withValues(alpha: 0.6)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: statusColor,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    trData(user.state),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Study Type
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              trData(user.studyTypeTitle),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                      color: Colors.white.withValues(alpha: 0.8),
                      size: 22,
                    ),
                  ],
                ),

                // Expanded Section: Status details, Specialization, Agreements, QR Pass Button
                if (_isExpanded) ...[
                  const SizedBox(height: 14),
                  Divider(color: Colors.white.withValues(alpha: 0.25), height: 1),
                  const SizedBox(height: 12),

                  if (!widget.isGuest && (user.formattedStateStart != null || user.statusKind != StudentStatusKind.studying)) ...[
                    _buildInfoRow(
                      tr('Статус'),
                      user.formattedStateStart != null
                          ? tr('{0} (с {1})', [trData(user.state), user.formattedStateStart])
                          : trData(user.state),
                    ),
                    const SizedBox(height: 8),
                  ],

                  if (user.specializationTitle != null && user.specializationTitle!.isNotEmpty) ...[
                    _buildInfoRow(tr('Специализация'), user.specializationTitle!),
                    const SizedBox(height: 8),
                  ],

                  if (user.agreements.isNotEmpty) ...[
                    _buildInfoRow(tr('Договор'), tr('{0} от {1}', [user.agreements.first.number, user.agreements.first.date])),
                    const SizedBox(height: 8),
                  ],

                  _buildInfoRow(tr('Общежитие'), user.hasDormitory ? tr('Предоставляется') : tr('Не требуется')),
                  const SizedBox(height: 12),

                  if (user.qrUrl != null && user.qrUrl!.isNotEmpty)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: theme.colorScheme.primary,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => QrPassDialog.show(
                          context,
                          qrUrl: user.qrUrl!,
                          studentName: user.fullName,
                          groupTitle: user.groupTitle,
                        ),
                        icon: const Icon(Icons.qr_code_rounded, size: 18),
                        label: Text(
                          tr('Открыть QR-пропуск на турникет'),
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.75),
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStudentPhoto(UserProfile user) {
    if (widget.isGuest || user.photoUrl == null || user.photoUrl!.isEmpty) {
      return Center(
        child: Text(
          widget.isGuest ? tr('Г') : user.initials,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      );
    }

    final photo = user.photoUrl!;
    if (photo.startsWith('data:image')) {
      try {
        final bytes = _photoBytes(photo);
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => Center(
            child: Text(
              user.initials,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        );
      } catch (_) {
        // Fallback to initials
      }
    } else {
      return CachedNetworkImage(
        imageUrl: photo,
        fit: BoxFit.cover,
        placeholder: (context, url) => Center(
          child: Text(
            user.initials,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
        ),
        errorWidget: (context, url, error) => Center(
          child: Text(
            user.initials,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
        ),
      );
    }

    return Center(
      child: Text(
        user.initials,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        ),
      ),
    );
  }
}

