import { useCashboxBalance } from '../../lib/useCashboxBalance';
import React from 'react';
import { ChevronRight } from 'lucide-react';
import { MobileHeader } from './MobileHeader';
import { EntryAdvertisement } from './EntryAdvertisement';
import { MobileDashboard } from './MobileDashboard';
import { MobileSubscribers } from './MobileSubscribers';
import { MobileMonthlyReports } from './MobileMonthlyReports';
import { MobileMonitor } from './MobileMonitor';
import { MobileSettings } from './MobileSettings';
import { MobileBottomNav } from '../MobileBottomNav';
import { WalletView } from '../WalletView';
import {
  Subscriber,
  SubscriptionTierPricing,
  GeneratorSpecs,
  LineDistribution,
  SettingsFolderItem,
  DeviceViewMode,
  MonthlyTariffRecord,
  Collector,
  AuditLogEntry,
} from '../../types';
import { SubscriptionInfo, SubscriptionWarningBanner } from '../SubscriptionStatusUI';
import { reconciledCashbox, summarizeSubscribers } from '../../utils/authoritativeAccounting';
import type { SecureResetResult } from '../SecureSystemReset';

interface MobileLayoutProps {
  activeTab: string;
  onTabChange: (tab: string) => void;
  subscribers: Subscriber[];
  pricingTiers: SubscriptionTierPricing[];
  monthlyTariffs?: MonthlyTariffRecord[];
  activeMonthId?: string;
  generatorSpecs: GeneratorSpecs;
  lines: LineDistribution[];
  folders: SettingsFolderItem[];
  darkMode: boolean;
  onToggleTheme: () => void;
  onLogout: () => void;
  viewMode: DeviceViewMode;
  onChangeViewMode: (mode: DeviceViewMode) => void;
  onOpenPricingModal: () => void;
  onOpenFolderModal: (folderKey: string) => void;
  onOpenNewSubscriberModal: () => void;
  onOpenSubscriberModal: (subscriber?: Subscriber | null) => void;
  onOpenReceiptModal: (subscriber: Subscriber) => void;
  onDeleteSubscriber: (subId: string) => void;
  onTogglePaymentStatus: (subId: string) => void;
  onUpdateSpecs: (newSpecs: Partial<GeneratorSpecs>) => void;
  onExportData: () => void;
  onResetData: () => void;
  subscriptionInfo?: SubscriptionInfo | null;
  subscriptionLoading?: boolean;
  collectors?: Collector[];
  auditLogs?: AuditLogEntry[];
  walletResetTimestamp?: string;
  onClearWalletLogs?: () => void;
  reportResetMarkers?: Array<{ year: number; resetAt: string }>;
  onResetReportYear?: (year: number) => void;
  isOwner?: boolean;
  onSecureReset?: (password: string) => Promise<SecureResetResult>;
}

export const MobileLayout: React.FC<MobileLayoutProps> = ({
  activeTab,
  onTabChange,
  subscribers,
  pricingTiers,
  monthlyTariffs = [],
  activeMonthId,
  generatorSpecs,
  lines,
  folders,
  darkMode,
  onToggleTheme,
  onLogout,
  viewMode,
  onChangeViewMode,
  onOpenPricingModal,
  onOpenFolderModal,
  onOpenNewSubscriberModal,
  onOpenSubscriberModal,
  onOpenReceiptModal,
  onDeleteSubscriber,
  onTogglePaymentStatus,
  onUpdateSpecs,
  onExportData,
  onResetData,
  subscriptionInfo = null,
  subscriptionLoading = false,
  collectors = [],
  auditLogs = [],
  walletResetTimestamp,
  onClearWalletLogs,
  reportResetMarkers,
  onResetReportYear,
  isOwner,
  onSecureReset,
}) => {
  // WORKMODE_MOBILELAYOUT_THEME_FALLBACK
  const __moldatkTheme = (() => { try { return localStorage.getItem('moldatk_mobile_theme') || 'ocean-calm'; } catch (e) { return 'ocean-calm'; } })();
  const __setMoldatkTheme = (theme: string) => { try { localStorage.setItem('moldatk_mobile_theme', theme); document.documentElement.setAttribute('data-moldatk-theme', theme); } catch (e) {} };
  // MOBILE_CASHBOX_SINGLE_SOURCE_V3
  const mobileCashboxSummary = summarizeSubscribers(subscribers, pricingTiers, activeMonthId);
  const mobileCashboxAmount = useCashboxBalance(reconciledCashbox(
    mobileCashboxSummary.collected,
    auditLogs,
    walletResetTimestamp,
    activeMonthId,
  ));

  return (
    <div data-moldatk-theme={__moldatkTheme} className="moldatk-responsive-screen moldatk-mobile-shell min-h-screen bg-[#F7F9FC] dark:bg-[#081521] text-slate-900 dark:text-slate-100 flex flex-col font-['Cairo',sans-serif] selection:bg-[#F2B544] selection:text-[#0B1F3B] pb-16">
      <div className="sticky top-0 z-40 w-full shrink-0">
        <MobileHeader
          generatorSpecs={generatorSpecs}
          darkMode={darkMode}
          onToggleTheme={onToggleTheme}
          onLogout={onLogout}
          onOpenPricingModal={onOpenPricingModal}
          showSyncStatus={activeTab === 'dashboard'}
        />
        {subscriptionInfo && <SubscriptionWarningBanner info={subscriptionInfo} />}
      </div>

      <EntryAdvertisement />
      <main className="flex-1 w-full max-w-lg mx-auto min-w-0">
        {activeTab === 'dashboard' && (
          <MobileDashboard
            subscribers={subscribers}
            pricingTiers={pricingTiers}
            generatorSpecs={generatorSpecs}
            lines={lines}
            onOpenPricingModal={onOpenPricingModal}
            onOpenNewSubscriberModal={onOpenNewSubscriberModal}
            onNavigateToTab={onTabChange}
            activeMonthId={activeMonthId}
            cashboxAmount={mobileCashboxAmount}
          />
        )}

        {activeTab === 'subscribers' && (
          <MobileSubscribers
            subscribers={subscribers}
            pricingTiers={pricingTiers}
            lines={lines}
            onTogglePaymentStatus={onTogglePaymentStatus}
            onOpenSubscriberModal={onOpenSubscriberModal}
            onOpenReceiptModal={onOpenReceiptModal}
            onDeleteSubscriber={onDeleteSubscriber}
          />
        )}

        {activeTab === 'reports' && (
          <>
            <div className="px-3.5 pt-3.5">
              <button
                type="button"
                onClick={() => onTabChange('settings')}
                className="inline-flex items-center gap-1 rounded-lg px-2 py-2 text-xs font-bold text-slate-700 dark:text-slate-200"
              >
                <ChevronRight className="h-4 w-4" aria-hidden="true" />
                الإعدادات
              </button>
            </div>
            <MobileMonthlyReports
              subscribers={subscribers}
              currency={generatorSpecs.currency || 'د.ع'}
              monthlyTariffs={monthlyTariffs}
              reportResetMarkers={reportResetMarkers}
              onResetYear={isOwner ? onResetReportYear : undefined}
            />
          </>
        )}

        {activeTab === 'wallet' && (
          <div className="p-3.5 pb-24">
            <WalletView
              subscribers={subscribers}
              pricingTiers={pricingTiers}
              activeMonthId={activeMonthId}
              collectors={collectors}
              auditLogs={auditLogs}
              walletResetTimestamp={walletResetTimestamp}
              currency={generatorSpecs.currency}
              onBack={() => onTabChange('dashboard')}
              onClearWalletLogs={onClearWalletLogs}
            />
          </div>
        )}

        {activeTab === 'monitor' && (
          <MobileMonitor
            generatorSpecs={generatorSpecs}
            onUpdateSpecs={onUpdateSpecs}
          />
        )}

        {activeTab === 'settings' && (
          <MobileSettings
            viewMode={viewMode}
            onChangeViewMode={onChangeViewMode}
            darkMode={darkMode}
            onToggleTheme={onToggleTheme}
            pricingTiers={pricingTiers}
            generatorSpecs={generatorSpecs}
            lines={lines}
            folders={folders}
            onOpenPricingModal={onOpenPricingModal}
            onOpenFolderModal={onOpenFolderModal}
            onOpenReports={() => onTabChange('reports')}
            onExportData={onExportData}
            onResetData={onResetData}
            subscriptionInfo={subscriptionInfo}
            subscriptionLoading={subscriptionLoading}
            isOwner={isOwner}
            onSecureReset={onSecureReset}
          />
        )}
      </main>

      <MobileBottomNav
        activeTab={activeTab}
        onTabChange={onTabChange}
        onOpenNewSubscriberModal={onOpenNewSubscriberModal}
        totalSubscribersCount={subscribers.length}
      />
    </div>
  );
};
