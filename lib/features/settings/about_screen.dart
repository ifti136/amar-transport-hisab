import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:transport_hisab/core/widgets/app_version_text.dart';

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.aboutTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Logo & Title
          Center(
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset(
                    'assets/images/logo.png', // i18n-ignore
                    width: 100,
                    height: 100,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Amar Transport Hisab', // i18n-ignore
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text(
                  'আমার ট্রান্সপোর্ট হিসাব', // i18n-ignore
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: AppVersionText(
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: theme.colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // About Description
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.aboutTitle, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(l10n.appAboutDesc, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Developer & Project Info
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Developer & Project', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)), // i18n-ignore
                  const SizedBox(height: 12),
                  _InfoRow(label: 'Developer', value: 'Iftekharul Islam (ifti136)'), // i18n-ignore
                  _InfoRow(label: 'Platform', value: 'Android (100% Offline)'), // i18n-ignore
                  _InfoRow(label: 'Database', value: 'SQLite (Drift)'), // i18n-ignore
                  _InfoRow(label: 'License', value: 'MIT Open Source License'), // i18n-ignore
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Version Changelog
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Version History & Updates', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)), // i18n-ignore
                  const SizedBox(height: 12),
                  // i18n-ignore: version history is historical release-note text.
                  _ChangelogItem(
                    version: 'v1.6.3', // i18n-ignore: historical release notes
                    date: 'January 2027', // i18n-ignore: historical release notes
                    changes: const [
                      'Fuel litres and driver salary keep exact values on edit',
                      'Wrong payments, driver entries and loan installments can be soft-deleted with audit history',
                      'After a backup restore, choose to upload restored books or replace with the cloud copy',
                      'Fuel and expense deletes and edits are atomic',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v1.6.2', // i18n-ignore: historical release notes
                    date: 'January 2027', // i18n-ignore: historical release notes
                    changes: const [
                      'Monthly salary accrual uses one deterministic sync ID per driver and month',
                      'Incremental sync pulls by server receive time, so late offline uploads are not skipped',
                      'Back-dated salary payments and loan installments cannot exceed what is owed',
                      'Amount to pay follows advance deduction changes',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v1.6.1', // i18n-ignore: historical release notes
                    date: 'January 2027', // i18n-ignore: historical release notes
                    changes: const [
                      'Editing a trip moves its customer payments, expenses and linked fuel records',
                      'Existing trip link mismatches repair automatically at startup',
                      'Cancelled-trip refunds are included in customer and van figures',
                      'Odometer and driver account views use deterministic data',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v1.6.0', // i18n-ignore: historical release notes
                    date: 'December 2026', // i18n-ignore: historical release notes
                    changes: const [
                      'Signed release build with a persistent release keystore',
                      'About and Settings show the installed version and build from the package',
                      'Documentation updated for JSON backups, optional Supabase sync, and the release process',
                      'Audit-log retention remains deferred',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v0.3.1', // i18n-ignore
                    date: 'November 2026', // i18n-ignore
                    changes: const [
                      'Fixed Receive Payment crash when opened from a trip detail',
                      'Monthly salary accrual now runs atomically at startup/resume with audit trail',
                      'Pay Salary now handles Taka/paisa conversion, Bengali digits, and deduction clamping correctly',
                      'Added per-van Net cash (all time) and Trip outstanding (all time) metrics',
                      'Standardized Add controls, empty states, and shared vehicle cards with expiry badges',
                      'Text scale clamped to 1.3x and expiry strip now shows alerts up to 30 days',
                      'Localized remaining hardcoded status, category, date, and expiry labels',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v0.3.0', // i18n-ignore
                    date: 'October 2026', // i18n-ignore
                    changes: const [
                      'Original database schema audit and migration validation across all 12 tables',
                      'Resolved Drift TableMigration temporary copy failure on custom_customer_name',
                      'Verified schema upgrade from v1 to v2 with 100% existing data preservation',
                      'Full dynamic vehicle filter across Trip, Expense, Fuel, and P&L reports',
                      'Vehicle loan editing and management from loan details and cards',
                      'First-run interactive onboarding walkthrough with custom top-bar branding',
                      'Persistent business/owner profile in Settings with backup synchronization',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v0.2.3', // i18n-ignore
                    date: 'October 2026', // i18n-ignore
                    changes: const [
                      'Automatic first-run interactive walkthrough on initial app launch',
                      'Onboarding business / owner name setup with live top bar branding',
                      'Configurable business / owner name in Settings with persistent SQLite backup',
                      'Full dynamic vehicle filter across Trip, Expense, Fuel, and P&L reports',
                      'Vehicle loan editing and management from loan details and cards',
                      'Comprehensive database call audit across all 12 Drift tables and DAOs',
                      'Toast notification system with animated overlays and multi-click guards',
                      'Automated cascade deletion between fuel records and diesel expense entries',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v0.2.2', // i18n-ignore
                    date: 'October 2026', // i18n-ignore
                    changes: const [
                      'Comprehensive database call audit across the entire application',
                      'Centralized AppToast with semantic styling, icons, and queue clearing',
                      'Double-click prevention (_isSaving) and loading spinners on all forms',
                      'Robust Bengali digit parsing for loans, installments, and salary entries',
                      'Cascade soft-delete consistency between diesel expenses and fuel records',
                      'Confirmed form dismissal and clean reset on "Save & Add Another"',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v0.2.1', // i18n-ignore
                    date: 'October 2026', // i18n-ignore
                    changes: const [
                      'Fixed dashboard profit card UI overflow and layout constraints',
                      'Display vehicle registration number in document expiry alerts',
                      'Optional customer selection & custom customer names on trips',
                      'Separate trip recording from completion with Pending/Completed actions',
                      'Fixed DAO runtime error on BaseDao and Comparison operator',
                      'Consolidated Fuel form into unified Expense section with 3 categories',
                      'Multi-item trip expenses with "Save & Add Another"',
                      'Future calendar date picker support up to 2100',
                      'Moved App Feature Walkthrough directly to Settings section',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v0.2.0', // i18n-ignore
                    date: 'October 2026', // i18n-ignore
                    changes: const [
                      'Distance input (km) in place of start/end odometer for trips',
                      'Dual expense tracking: Trip Expense vs Vehicle Expense',
                      'Customizable Expense Categories in Settings',
                      'Removed odometer requirement from fuel entry',
                      'Multi-click prevention and confirmation notices for all forms',
                      'Fixed continuous loading in Trip, Expense, and Fuel reports',
                      'Integrated official transport van app logo',
                      'Streamlined settings with dedicated About sub-section',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v0.1.0', // i18n-ignore
                    date: 'October 2026', // i18n-ignore
                    changes: const [
                      'Persistent bottom navigation across tabs',
                      'Dedicated settings with inline Language & Theme toggles',
                      'Biometric and PIN app lock security',
                      'Vehicle document expiration alerts',
                      'Full financial report suite with PDF & Excel exports',
                      'Reliable local database backup & restore',
                    ],
                  ),
                  const Divider(height: 20),
                  _ChangelogItem(
                    version: 'v0.0.1 (Initial)', // i18n-ignore
                    date: 'October 2026', // i18n-ignore
                    changes: const [
                      'Core SQLite schema, 64-bit integer paisa accounting engine',
                      'Bengali numeral parsing and Lakh/Crore BDT currency formatting',
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          Text(value, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _ChangelogItem extends StatelessWidget {
  final String version;
  final String date;
  final List<String> changes;

  const _ChangelogItem({
    required this.version,
    required this.date,
    required this.changes,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(version, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(date, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: 6),
        ...changes.map((c) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('• ', style: TextStyle(fontWeight: FontWeight.bold)), // i18n-ignore
              Expanded(child: Text(c, style: Theme.of(context).textTheme.bodySmall)),
            ],
          ),
        )),
      ],
    );
  }
}
