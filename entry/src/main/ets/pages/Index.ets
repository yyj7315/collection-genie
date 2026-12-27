import { common } from '@kit.AbilityKit';
import { promptAction, window } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { detectBarcode, scanBarcode, scanCore } from '@kit.ScanKit';
import {
  AddCollectionResult,
  CollectionItem,
  CollectionRepository
} from '../data/CollectionRepository';
import {
  UpdateManifest,
  UpdateService
} from '../data/UpdateService';

const PRIVACY_POLICY_URL: string =
  'https://github.com/yyj7315/collection-genie/blob/main/PRIVACY.md';

@Component
struct MetricCardView {
  @Prop label: string;
  @Prop value: string;
  @Prop color: string;

  build() {
    Column({ space: 4 }) {
      Text(this.value)
        .fontSize(28)
        .lineHeight(34)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.color)
      Text(this.label)
        .fontSize(13)
        .lineHeight(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#5F7169')
    }
    .layoutWeight(1)
    .padding({ top: 14, bottom: 14 })
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
  }
}

@Entry
@Component
struct Index {
  private repository: CollectionRepository = CollectionRepository.getInstance();
  private initialized: boolean = false;
  private drainingShares: boolean = false;

  @StorageLink('shareSignal')
  @Watch('onShareSignalChanged')
  shareSignal: number = 0;
  @StorageProp('shareTestResult') shareTestResult: string = '';

  @State activeTab: number = 0;
  @State items: CollectionItem[] = [];
  @State categories: string[] = ['全部'];
  @State editableCategories: string[] = [];
  @State searchText: string = '';
  @State newCategoryName: string = '';
  @State selectedCategory: string = '全部';
  @State newestFirst: boolean = true;
  @State selectedItem: CollectionItem | null = null;
  @State detailCategory: string = '';
  @State detailStatus: string = '';
  @State detailNotesDraft: string = '';
  @State shareNotice: string = '';
  @State shareNoticeSuccess: boolean = true;
  @State quickActionBusy: boolean = false;
  @State loading: boolean = true;
  @State bottomSafeInset: number = 40;
  @State detailUpdating: boolean = false;
  @State detailDeleteArmed: boolean = false;
  @State currentVersion: string = '未知';
  @State updateManifestUrl: string = '';
  @State updateBusy: boolean = false;
  @State updateAvailable: boolean = false;
  @State updateVersionName: string = '';
  @State updateDownloadUrl: string = '';
  @State updateSha256: string = '';
  @State updateReleaseNotes: string = '';
  @State updateStatus: string = '';
  @State updateStatusSuccess: boolean = true;

  aboutToAppear(): void {
    this.initialize();
  }

  onPageShow(): void {
    if (this.initialized) {
      this.refreshForForeground();
      this.consumePendingShare();
    }
  }

  private async initialize(): Promise<void> {
    if (this.initialized) {
      return;
    }
    try {
      const context = getContext(this) as common.UIAbilityContext;
      await this.updateBottomSafeInset(context);
      await this.initializeContent(context);
    } catch (error) {
      this.loading = false;
      this.shareNoticeSuccess = false;
      this.shareNotice = `本地数据初始化失败：${String(error)}`;
    }
  }

  private async initializeContent(context: common.UIAbilityContext): Promise<void> {
    try {
      await this.repository.initialize(context);
      this.currentVersion = UpdateService.getCurrentVersionName();
      this.updateManifestUrl = await UpdateService.getManifestUrl(context);
      this.initialized = true;
      await this.refreshItems();
      this.consumePendingShare();
    } catch (error) {
      this.loading = false;
      this.shareNoticeSuccess = false;
      this.shareNotice = `本地数据初始化失败：${String(error)}`;
    }
  }

  private async openPrivacyPolicy(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    try {
      await context.openLink(PRIVACY_POLICY_URL);
    } catch (error) {
      promptAction.showToast({ message: `无法打开隐私政策：${String(error)}` });
    }
  }

  private async updateBottomSafeInset(context: common.UIAbilityContext): Promise<void> {
    try {
      const mainWindow = await window.getLastWindow(context);
      const systemArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const indicatorArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const systemHeight = systemArea.visible ? systemArea.bottomRect.height : 0;
      const indicatorHeight = indicatorArea.visible ? indicatorArea.bottomRect.height : 0;
      const bottomHeight = Math.max(systemHeight, indicatorHeight);
      this.bottomSafeInset = Math.min(56, Math.max(40, Math.ceil(px2vp(bottomHeight)) + 10));
    } catch (error) {
      this.bottomSafeInset = 40;
    }
  }

  onShareSignalChanged(): void {
    if (this.initialized) {
      this.consumePendingShare();
    }
  }

  private async consumePendingShare(): Promise<void> {
    if (this.drainingShares) {
      return;
    }
    this.drainingShares = true;
    try {
      let pending = AppStorage.get<string[]>('pendingSharePayloads') ?? [];
      while (pending.length > 0) {
        if (!await this.savePayload(pending[0], '分享内容')) {
          return;
        }
        pending = (AppStorage.get<string[]>('pendingSharePayloads') ?? []).slice(1);
        AppStorage.setOrCreate('pendingSharePayloads', pending);
      }
    } finally {
      this.drainingShares = false;
    }
  }

  private async refreshItems(): Promise<void> {
    this.items = await this.repository.getAll();
    this.editableCategories = await this.repository.getCategories();
    const allCategories: string[] = ['全部'];
    for (let index = 0; index < this.editableCategories.length; index++) {
      allCategories.push(this.editableCategories[index]);
    }
    this.categories = allCategories;
    if (!this.categories.includes(this.selectedCategory)) {
      this.selectedCategory = '全部';
    }
    this.loading = false;
    if (this.selectedItem !== null) {
      const selectedId = this.selectedItem.id;
      const updated = await this.repository.findById(selectedId);
      if (this.selectedItem !== null && this.selectedItem.id === selectedId) {
        if (updated === null) {
          this.closeDetail();
        } else {
          this.selectedItem = updated;
          this.detailCategory = updated.category;
          this.detailStatus = updated.status;
        }
      }
    }
  }

  private async savePayload(payload: string, origin: string): Promise<boolean> {
    let result: AddCollectionResult;
    try {
      result = await this.repository.addFromShare(payload);
    } catch (error) {
      this.shareNoticeSuccess = false;
      this.shareNotice = `${origin}收录失败：${String(error)}`;
      return false;
    }
    this.closeDetail();
    this.activeTab = 1;
    try {
      await this.refreshItems();
      this.shareNoticeSuccess = true;
      this.shareNotice = result.created
        ? `已从${origin}收录到「${result.category}」`
        : `这条内容已经收藏过，本次记录次数已累计`;
    } catch (error) {
      this.shareNoticeSuccess = false;
      this.shareNotice = `收藏已保存，列表暂未刷新：${String(error)}`;
    }
    return true;
  }

  private async collectFromClipboard(): Promise<void> {
    if (this.quickActionBusy) {
      return;
    }
    this.quickActionBusy = true;
    try {
      const board = pasteboard.getSystemPasteboard();
      const hasData = await board.hasData();
      if (!hasData) {
        this.shareNoticeSuccess = false;
        this.shareNotice = '剪贴板为空，请先复制视频分享文字或链接。';
        return;
      }
      const data = await board.getData();
      const text = data.getPrimaryText().trim();
      if (text.length === 0) {
        this.shareNoticeSuccess = false;
        this.shareNotice = '剪贴板里没有可收录的文本。';
        return;
      }
      if (this.extractHttpUrl(text).length === 0) {
        this.shareNoticeSuccess = false;
        this.shareNotice = '没有在剪贴板中找到 http(s) 链接，请复制完整的分享文字后再试。';
        return;
      }
      await this.savePayload(text, '剪贴板');
    } catch (error) {
      this.shareNoticeSuccess = false;
      this.shareNotice = `读取剪贴板失败：${String(error)}`;
    } finally {
      this.quickActionBusy = false;
    }
  }

  private async collectFromScreenshotQRCode(): Promise<void> {
    if (this.quickActionBusy) {
      return;
    }
    this.quickActionBusy = true;
    this.shareNotice = '';
    try {
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 1;
      const picker = new photoAccessHelper.PhotoViewPicker();
      const selected = await picker.select(options);
      if (selected.photoUris.length === 0) {
        return;
      }
      const scanOptions: scanBarcode.ScanOptions = {
        scanTypes: [scanCore.ScanType.QR_CODE]
      };
      const results = await detectBarcode.decode(
        { uri: selected.photoUris[0] },
        scanOptions
      );
      let payload = '';
      for (let index = 0; index < results.length; index++) {
        payload = this.extractHttpUrl(results[index].originalValue);
        if (payload.length > 0) {
          break;
        }
      }
      if (payload.length === 0) {
        this.shareNoticeSuccess = false;
        this.shareNotice = '图片中没有识别到包含网址的二维码。';
        return;
      }
      await this.savePayload(payload, '截图二维码');
    } catch (error) {
      this.shareNoticeSuccess = false;
      this.shareNotice = `截图二维码识别失败：${String(error)}`;
    } finally {
      this.quickActionBusy = false;
    }
  }

  private extractHttpUrl(value: string): string {
    const match: RegExpMatchArray | null = value.match(/https?:\/\/[^\s，。！？；;]+/i);
    if (match === null) {
      return '';
    }
    let url = match[0].trim();
    while (url.length > 0 && '.,!?;:，。！？；：）)】]'.includes(url.charAt(url.length - 1))) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  private async createCategory(): Promise<void> {
    try {
      const created = await this.repository.addCategory(this.newCategoryName);
      this.newCategoryName = '';
      await this.refreshItems();
      this.selectedCategory = created;
      this.activeTab = 1;
      this.shareNoticeSuccess = true;
      this.shareNotice = `已新增归类「${created}」，可在内容详情中选择它。`;
    } catch (error) {
      promptAction.showToast({ message: String(error) });
    }
  }

  private async refreshForForeground(): Promise<void> {
    try {
      await this.refreshItems();
    } catch (error) {
      this.shareNoticeSuccess = false;
      this.shareNotice = `列表刷新失败：${String(error)}`;
    }
  }

  private async saveUpdateManifestUrl(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    try {
      await UpdateService.saveManifestUrl(context, this.updateManifestUrl);
      this.updateStatusSuccess = true;
      this.updateStatus = '更新清单地址已保存。';
    } catch (error) {
      this.updateStatusSuccess = false;
      this.updateStatus = `更新地址保存失败：${String(error)}`;
    }
  }

  private async checkForUpdates(): Promise<void> {
    if (this.updateBusy) {
      return;
    }
    this.updateBusy = true;
    this.updateAvailable = false;
    this.updateStatus = '正在检查新版本…';
    this.updateStatusSuccess = true;
    const context = getContext(this) as common.UIAbilityContext;
    try {
      const appGalleryResult = await UpdateService.checkAppGallery(context);
      if (appGalleryResult.updateAvailable) {
        this.updateStatusSuccess = true;
        this.updateStatus = appGalleryResult.message;
        return;
      }
      if (appGalleryResult.checked) {
        this.updateStatusSuccess = true;
        this.updateStatus = `当前已是最新版本 v${this.currentVersion}`;
        return;
      }

      const manifest = await UpdateService.fetchManifest(this.updateManifestUrl);
      if (!UpdateService.hasNewerVersion(manifest)) {
        this.updateStatusSuccess = true;
        this.updateStatus = `当前已是最新版本 v${this.currentVersion}`;
        return;
      }
      this.updateAvailable = true;
      this.updateVersionName = manifest.versionName;
      this.updateDownloadUrl = manifest.downloadUrl;
      this.updateSha256 = manifest.sha256;
      this.updateReleaseNotes = manifest.releaseNotes;
      this.updateStatusSuccess = true;
      this.updateStatus = `发现新版本 v${manifest.versionName}`;
    } catch (error) {
      this.updateStatusSuccess = true;
      this.updateStatus = `暂时无法连接版本服务，请稍后重试。当前版本 v${this.currentVersion}`;
    } finally {
      this.updateBusy = false;
    }
  }

  private async downloadUpdate(): Promise<void> {
    if (this.updateBusy || !this.updateAvailable) {
      return;
    }
    this.updateBusy = true;
    this.updateStatusSuccess = true;
    this.updateStatus = '正在下载升级包…';
    const context = getContext(this) as common.UIAbilityContext;
    const manifest: UpdateManifest = {
      versionName: this.updateVersionName,
      versionCode: 0,
      downloadUrl: this.updateDownloadUrl,
      sha256: this.updateSha256,
      releaseNotes: this.updateReleaseNotes,
      publishedAt: ''
    };
    try {
      const downloaded = await UpdateService.downloadAndVerify(
        context,
        manifest,
        (received: number, total: number) => {
          if (total > 0) {
            const percent = Math.min(99, Math.floor(received * 100 / total));
            this.updateStatus = `正在下载升级包…${percent}%`;
          }
        }
      );
      this.updateStatus = 'SHA-256 校验通过，请选择保存位置。';
      const saved = await UpdateService.saveVerifiedPackage(context, downloaded);
      this.updateStatusSuccess = true;
      this.updateStatus = saved
        ? '安装包已校验并保存。应用市场版本请通过应用市场更新。'
        : '已取消保存安装包。';
    } catch (error) {
      this.updateStatusSuccess = false;
      this.updateStatus = `下载或保存安装包失败：${String(error)}`;
    } finally {
      this.updateBusy = false;
    }
  }

  private filteredItems(): CollectionItem[] {
    const keyword = this.searchText.trim().toLowerCase();
    const filtered = this.items.filter((item: CollectionItem) => {
      const categoryMatched = this.selectedCategory === '全部' ||
        item.category === this.selectedCategory;
      if (!categoryMatched) {
        return false;
      }
      if (keyword.length === 0) {
        return true;
      }
      return item.title.toLowerCase().includes(keyword) ||
        item.tags.toLowerCase().includes(keyword) ||
        item.notes.toLowerCase().includes(keyword) ||
        item.author.toLowerCase().includes(keyword);
    });
    return filtered.sort((left: CollectionItem, right: CollectionItem) =>
      this.newestFirst
        ? right.collect_time - left.collect_time || right.id - left.id
        : left.collect_time - right.collect_time || left.id - right.id
    );
  }

  private categoryCount(category: string): number {
    return this.items.filter((item: CollectionItem) => item.category === category).length;
  }

  private categoryBarWidth(category: string): string {
    const count = this.categoryCount(category);
    if (count === 0) {
      return '8vp';
    }
    const percent = Math.max(6, Math.round(count * 100 / Math.max(1, this.items.length)));
    return `${percent}%`;
  }

  private statusCount(status: string): number {
    return this.items.filter((item: CollectionItem) => item.status === status).length;
  }

  private duplicateCount(): number {
    return this.items.filter((item: CollectionItem) => item.share_count > 1).length;
  }

  private staleCount(): number {
    const threshold = Date.now() - 30 * 24 * 60 * 60 * 1000;
    return this.items.filter((item: CollectionItem) =>
      item.status !== '已完成' &&
      item.last_opened_time === 0 &&
      item.collect_time < threshold
    ).length;
  }

  private recentItems(): CollectionItem[] {
    return this.items.slice(0, 4);
  }

  private reviewItem(): CollectionItem | null {
    if (this.items.length === 0) {
      return null;
    }
    const unread = this.items.filter((item: CollectionItem) => item.status === '未看');
    const pool = unread.length > 0 ? unread : this.items;
    return pool[Math.floor(Date.now() / 60000) % pool.length];
  }

  private openDetail(id: number): void {
    const item = this.items.find((candidate: CollectionItem) => candidate.id === id);
    if (item === undefined) {
      return;
    }
    this.detailDeleteArmed = false;
    this.selectedItem = item;
    this.detailCategory = item.category;
    this.detailStatus = item.status;
    this.detailNotesDraft = item.notes;
  }

  private closeDetail(): void {
    this.detailDeleteArmed = false;
    this.selectedItem = null;
    this.detailCategory = '';
    this.detailStatus = '';
    this.detailNotesDraft = '';
  }

  private async openOriginal(item: CollectionItem): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      await context.openLink(item.original_url);
      await this.repository.recordOpen(item.id);
      await this.refreshItems();
    } catch (error) {
      promptAction.showToast({ message: `无法打开原链接：${String(error)}` });
    }
  }

  private async copyLink(item: CollectionItem): Promise<void> {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, item.original_url);
      await pasteboard.getSystemPasteboard().setData(data);
      promptAction.showToast({ message: '链接已复制' });
    } catch (error) {
      promptAction.showToast({ message: `复制失败：${String(error)}` });
    }
  }

  private async setStatus(item: CollectionItem, status: string): Promise<void> {
    if (this.detailUpdating || this.detailStatus === status) {
      return;
    }
    this.detailUpdating = true;
    try {
      await this.repository.updateStatus(item.id, status);
      await this.refreshItems();
      promptAction.showToast({ message: `状态已更新为「${status}」` });
    } catch (error) {
      await this.refreshItems();
      promptAction.showToast({ message: `状态更新失败：${String(error)}` });
    } finally {
      this.detailUpdating = false;
    }
  }

  private async setCategory(item: CollectionItem, category: string): Promise<void> {
    if (this.detailUpdating || this.detailCategory === category) {
      return;
    }
    this.detailUpdating = true;
    try {
      await this.repository.updateCategory(item.id, category);
      await this.refreshItems();
      promptAction.showToast({ message: `已归类到「${category}」` });
    } catch (error) {
      await this.refreshItems();
      promptAction.showToast({ message: `归类更新失败：${String(error)}` });
    } finally {
      this.detailUpdating = false;
    }
  }

  private applyItemUpdate(updated: CollectionItem): void {
    this.items = this.items.map((item: CollectionItem): CollectionItem => {
      return item.id === updated.id ? updated : item;
    });
    if (this.selectedItem !== null && this.selectedItem.id === updated.id) {
      this.selectedItem = updated;
      this.detailCategory = updated.category;
      this.detailStatus = updated.status;
    }
  }

  private async saveNotes(item: CollectionItem): Promise<void> {
    if (this.detailUpdating) {
      return;
    }
    this.detailUpdating = true;
    try {
      await this.repository.updateNotes(item.id, this.detailNotesDraft);
      const updated = await this.repository.findById(item.id);
      if (updated !== null) {
        this.applyItemUpdate(updated);
        promptAction.showToast({ message: '笔记已保存' });
      }
    } catch (error) {
      promptAction.showToast({ message: `保存笔记失败：${String(error)}` });
    } finally {
      this.detailUpdating = false;
    }
  }

  private async deleteCurrent(): Promise<void> {
    if (this.selectedItem === null) {
      return;
    }
    if (!this.detailDeleteArmed) {
      this.detailDeleteArmed = true;
      promptAction.showToast({ message: '再次点击即可删除本应用记录' });
      return;
    }
    await this.repository.deleteById(this.selectedItem.id);
    this.closeDetail();
    await this.refreshItems();
  }

  private formatDate(timestamp: number): string {
    if (timestamp <= 0) {
      return '尚未打开';
    }
    const date = new Date(timestamp);
    const month = (date.getMonth() + 1).toString().padStart(2, '0');
    const day = date.getDate().toString().padStart(2, '0');
    return `${month}-${day}`;
  }

  private categoryColor(category: string): string {
    switch (category) {
      case '健康运动':
        return '#0E8A6B';
      case '学习成长':
        return '#2563EB';
      case '科技数码':
        return '#5E5ADB';
      case '影视娱乐':
        return '#E8556D';
      case '生活方式':
        return '#C27A2E';
      case '美食':
        return '#D06C2B';
      case '旅行':
        return '#2C879A';
      default:
        return '#6B7C76';
    }
  }

  private categoryIcon(category: string): string {
    switch (category) {
      case '健康运动':
        return '动';
      case '学习成长':
        return '学';
      case '科技数码':
        return '科';
      case '影视娱乐':
        return '影';
      case '生活方式':
        return '生';
      case '美食':
        return '食';
      case '旅行':
        return '旅';
      default:
        return '收';
    }
  }

  private collectionCardKey(item: CollectionItem): string {
    return JSON.stringify([
      item.id.toString(), item.title, item.category, item.source, item.status,
      item.share_count.toString(), item.open_count.toString(), item.last_opened_time.toString()
    ]);
  }

  @Builder
  private SectionTitle(title: string, subtitle: string) {
    Column({ space: 2 }) {
      Text(title)
        .fontSize(20)
        .lineHeight(26)
        .fontWeight(FontWeight.Bold)
        .fontColor('#172621')
      if (subtitle.length > 0) {
        Text(subtitle)
          .fontSize(13)
          .lineHeight(18)
          .fontColor('#5F7169')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private CollectionCard(item: CollectionItem, compact: boolean = false) {
    Column({ space: 10 }) {
      Row() {
        Row({ space: 10 }) {
          Text(this.categoryIcon(item.category))
            .width(36)
            .height(36)
            .textAlign(TextAlign.Center)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .backgroundColor(this.categoryColor(item.category))
            .borderRadius(10)
          Column({ space: 2 }) {
            Text(item.category)
              .fontSize(13)
              .lineHeight(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.categoryColor(item.category))
            Text(item.source)
              .fontSize(12)
              .lineHeight(16)
              .fontColor('#93A39C')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
        }
        Blank()
        if (item.share_count > 1) {
          Text(`分享 ${item.share_count} 次`)
            .fontSize(11)
            .fontColor('#8A6420')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor('#FFF3D4')
            .borderRadius(10)
        } else if (item.status === '未看') {
          Text('')
            .width(8)
            .height(8)
            .backgroundColor('#0E8A6B')
            .borderRadius(4)
        }
      }
      .width('100%')

      Text(item.title)
        .fontSize(compact ? 16 : 16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#172621')
        .lineHeight(25)
        .maxLines(compact ? 2 : 3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Row({ space: 12 }) {
        Text(item.status)
          .fontSize(12)
          .lineHeight(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(item.status === '已完成' ? '#5F7169' : '#0E8A6B')
        Text(`打开 ${item.open_count} 次`)
          .fontSize(12)
          .lineHeight(16)
          .fontColor('#93A39C')
        if (item.last_opened_time > 0) {
          Text(`最近 ${this.formatDate(item.last_opened_time)}`)
            .fontSize(12)
            .lineHeight(16)
            .fontColor('#93A39C')
        }
        Blank()
        Text(this.formatDate(item.collect_time))
          .fontSize(12)
          .lineHeight(16)
          .fontColor('#93A39C')
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
    .onClick(() => {
      this.openDetail(item.id);
    })
  }

  @Builder
  private EmptyState(title: string, description: string) {
    Column({ space: 10 }) {
      Text('+')
        .fontSize(40)
        .fontColor('#B8CBC3')
      Text(title)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#172621')
      Text(description)
        .fontSize(13)
        .lineHeight(21)
        .fontColor('#5F7169')
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 40, bottom: 40, left: 24, right: 24 })
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
  }

  @Builder
  private HomePage() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text('收藏夹精灵')
            .fontSize(32)
            .lineHeight(42)
            .fontWeight(FontWeight.Bold)
            .fontColor('#172621')
          Text('把刷到的好内容，重新变成看得见、找得到、看得完的收藏。')
            .fontSize(14)
            .lineHeight(22)
            .fontColor('#5F7169')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ top: 8 })

        Row({ space: 10 }) {
          MetricCardView({ label: '总收藏', value: this.items.length.toString(), color: '#0E8A6B' })
          MetricCardView({
            label: '未完成',
            value: (this.items.length - this.statusCount('已完成')).toString(),
            color: '#B96A00'
          })
          MetricCardView({ label: '重复分享', value: this.duplicateCount().toString(), color: '#5E5ADB' })
        }
        .width('100%')

        Column({ space: 14 }) {
          Row({ space: 10 }) {
            Column({ space: 4 }) {
              Text('快捷收录')
                .fontSize(18)
                .lineHeight(24)
                .fontWeight(FontWeight.Bold)
                .fontColor('#172621')
              Text('不用切换分享面板，复制链接或选一张截图即可')
                .fontSize(13)
                .lineHeight(19)
                .fontColor('#5F7169')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Text('本地处理')
              .fontSize(11)
              .lineHeight(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#0E8A6B')
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .backgroundColor('#E3F2EC')
              .borderRadius(14)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          Row({ space: 10 }) {
            PasteButton({
              icon: PasteIconStyle.LINES,
              text: PasteDescription.PASTE,
              buttonType: ButtonType.Capsule
            })
              .width('48%')
              .height(50)
              .fontSize(15)
              .backgroundColor('#0E8A6B')
              .fontColor('#FFFFFF')
              .enabled(!this.quickActionBusy)
              .onClick((event: ClickEvent, result: PasteButtonOnClickResult) => {
                if (result === PasteButtonOnClickResult.SUCCESS) {
                  this.collectFromClipboard();
                } else {
                  this.shareNoticeSuccess = false;
                  this.shareNotice = '系统未授予本次剪贴板读取权限。';
                }
              })
            Button() {
              Row({ space: 8 }) {
                Image($r('app.media.ic_qr'))
                  .width(20)
                  .height(20)
                  .objectFit(ImageFit.Contain)
                Text('识别截图二维码')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#0E8A6B')
              }
              .alignItems(VerticalAlign.Center)
              .justifyContent(FlexAlign.Center)
            }
            .layoutWeight(1)
            .height(50)
            .padding(0)
            .backgroundColor('#E3F2EC')
            .borderRadius(25)
            .enabled(!this.quickActionBusy)
            .opacity(this.quickActionBusy ? 0.6 : 1)
            .onClick(() => {
              this.collectFromScreenshotQRCode();
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text('只在点击按钮时读取剪贴板或选择图片；不会在后台读取。')
            .fontSize(12)
            .lineHeight(17)
            .fontColor('#93A39C')
            .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(18)
        .backgroundColor('#FFFFFF')
        .borderRadius(24)

        if (this.shareNotice.length > 0) {
          Row({ space: 10 }) {
            Text(this.shareNoticeSuccess ? '✓' : '!')
              .width(24)
              .height(24)
              .textAlign(TextAlign.Center)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.shareNoticeSuccess ? '#0B6B53' : '#A33D32')
              .backgroundColor(this.shareNoticeSuccess ? '#FFFFFF' : '#FBE7E3')
              .borderRadius(12)
            Text(this.shareNotice)
              .fontSize(13)
              .lineHeight(19)
              .fontColor(this.shareNoticeSuccess ? '#0B6B53' : '#8E352C')
              .layoutWeight(1)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(this.shareNoticeSuccess ? '#E3F2EC' : '#FFF0ED')
          .borderRadius(16)
        }

        Column({ space: 12 }) {
          this.SectionTitle('今天回看一条', '从收藏里挑一条，别只是存起来')
          if (this.reviewItem() !== null) {
            this.CollectionCard(this.reviewItem() as CollectionItem, true)
          } else {
            this.EmptyState('还没有收藏', '在支持的应用中点击分享，再选择收藏夹精灵即可开始收录。')
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column({ space: 12 }) {
          Row() {
            Column({ space: 2 }) {
              Text('最近收录')
                .fontSize(20)
                .lineHeight(26)
                .fontWeight(FontWeight.Bold)
                .fontColor('#172621')
              Text('最新进入收藏库的内容')
                .fontSize(13)
                .lineHeight(18)
                .fontColor('#5F7169')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Text('查看全部')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#0E8A6B')
              .onClick(() => {
                this.activeTab = 1;
                this.selectedCategory = '全部';
              })
          }
          .width('100%')

          ForEach(this.recentItems(), (item: CollectionItem) => {
            this.CollectionCard(item, true)
          }, (item: CollectionItem) => this.collectionCardKey(item))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ bottom: 18 })
      }
      .padding({ left: 20, right: 20 })
      .width('100%')
    }
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  private LibraryPage() {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 2 }) {
          Text('内容库')
            .fontSize(32)
            .lineHeight(40)
            .fontWeight(FontWeight.Bold)
            .fontColor('#172621')
          Text(`${this.filteredItems().length} 条结果`)
            .fontSize(13)
            .lineHeight(18)
            .fontColor('#5F7169')
        }
        .alignItems(HorizontalAlign.Start)
        Blank()
        Row({ space: 4 }) {
          Text(this.newestFirst ? '最新优先' : '最早优先')
            .fontSize(13)
            .lineHeight(18)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0E8A6B')
          Image($r('app.media.ic_chevron_down'))
            .width(14)
            .height(14)
            .objectFit(ImageFit.Contain)
        }
        .padding({ left: 12, right: 10, top: 9, bottom: 9 })
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .onClick(() => {
          this.newestFirst = !this.newestFirst;
        })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8 })

      Row() {
        Row({ space: 10 }) {
          Image($r('app.media.ic_search'))
            .width(18)
            .height(18)
            .objectFit(ImageFit.Contain)
          TextInput({ placeholder: '搜索标题、作者、标签或笔记', text: this.searchText })
            .layoutWeight(1)
            .height(44)
            .padding(0)
            .fontSize(14)
            .fontColor('#172621')
            .placeholderColor('#93A39C')
            .caretColor('#0E8A6B')
            .backgroundColor(Color.Transparent)
            .onChange((value: string) => {
              this.searchText = value;
            })
        }
        .width('100%')
        .height(48)
        .padding({ left: 14, right: 10 })
        .backgroundColor('#FFFFFF')
        .borderRadius(16)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 20, right: 20 })

      Row({ space: 10 }) {
        TextInput({ placeholder: '新增自己的归类，例如「产品」', text: this.newCategoryName })
          .layoutWeight(1)
          .height(46)
          .fontSize(13)
          .fontColor('#172621')
          .placeholderColor('#93A39C')
          .caretColor('#0E8A6B')
          .maxLength(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.newCategoryName = value;
          })
          .onSubmit(() => {
            this.createCategory();
          })
        Button('新增归类')
          .height(46)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .backgroundColor('#E3F2EC')
          .fontColor('#0E8A6B')
          .borderRadius(23)
          .onClick(() => {
            this.createCategory();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20 })

      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.categories, (category: string) => {
            Text(category === '全部' ? `全部 ${this.items.length}` : `${category} ${this.categoryCount(category)}`)
              .fontSize(13)
              .lineHeight(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.selectedCategory === category ? '#FFFFFF' : '#4A5C54')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .backgroundColor(this.selectedCategory === category ? '#0E8A6B' : '#FFFFFF')
              .border({ width: 1, color: this.selectedCategory === category ? '#0E8A6B' : '#E4ECE8' })
              .borderRadius(17)
              .onClick(() => {
                this.selectedCategory = category;
              })
          }, (category: string) => category)
        }
        .padding({ left: 20, right: 20 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .height(36)

      Scroll() {
        Column({ space: 12 }) {
          if (this.loading) {
            LoadingProgress()
              .width(42)
              .height(42)
              .color('#0E8A6B')
              .margin({ top: 60 })
          } else if (this.filteredItems().length === 0) {
            this.EmptyState(
              this.items.length === 0 ? '内容库还是空的' : '没有符合条件的内容',
              this.items.length === 0
                ? '从任意支持的应用分享一条内容到这里，系统会自动识别来源并分类保存。'
                : '试试更换分类或清空搜索关键词。'
            )
          } else {
            ForEach(this.filteredItems(), (item: CollectionItem) => {
              this.CollectionCard(item)
            }, (item: CollectionItem) => this.collectionCardKey(item))
          }
        }
        .padding({ left: 20, right: 20, bottom: 18 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  private StatsPage() {
    Scroll() {
      Column({ space: 16 }) {
        Column() {
          this.SectionTitle('收藏概览', '用数据看见你的内容消费习惯')
        }
        .padding({ top: 8 })

        Row({ space: 10 }) {
          MetricCardView({
            label: '已打开',
            value: this.items.filter((item: CollectionItem) => item.open_count > 0).length.toString(),
            color: '#2563EB'
          })
          MetricCardView({ label: '已完成', value: this.statusCount('已完成').toString(), color: '#0E8A6B' })
          MetricCardView({ label: '待清理', value: this.staleCount().toString(), color: '#B96A00' })
        }
        .width('100%')

        Column({ space: 14 }) {
          Column({ space: 4 }) {
            Text('分类分布')
              .fontSize(18)
              .lineHeight(24)
              .fontWeight(FontWeight.Bold)
              .fontColor('#172621')
            Text('自动分类结果，可在详情页随时修改')
              .fontSize(13)
              .lineHeight(18)
              .fontColor('#5F7169')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          ForEach(this.editableCategories, (category: string) => {
            Column({ space: 6 }) {
              Row() {
                Text(category)
                  .fontSize(14)
                  .lineHeight(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#172621')
                Blank()
                Text(`${this.categoryCount(category)} 条`)
                  .fontSize(12)
                  .lineHeight(16)
                  .fontColor('#93A39C')
              }
              .width('100%')
              Row() {
                Row()
                  .height(8)
                  .width(this.categoryBarWidth(category))
                  .backgroundColor(this.categoryColor(category))
                  .borderRadius(4)
              }
              .width('100%')
              .height(8)
              .backgroundColor('#EAF2EE')
              .borderRadius(4)
            }
            .width('100%')
          }, (category: string) => category)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(18)
        .backgroundColor('#FFFFFF')
        .borderRadius(24)

        Row({ space: 10 }) {
          Image($r('app.media.ic_bulb'))
            .width(18)
            .height(18)
            .objectFit(ImageFit.Contain)
          Text('每 30 天清理一次，收藏才不会变成负担')
            .fontSize(13)
            .lineHeight(18)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0B6B53')
            .layoutWeight(1)
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#E3F2EC')
        .borderRadius(20)
        .alignItems(VerticalAlign.Center)

        Column({ space: 12 }) {
          this.SectionTitle('清理建议', '重复不等于无用，清理前请先确认')
          Row() {
            Text('30 天未打开')
              .fontSize(14)
              .lineHeight(20)
              .fontWeight(FontWeight.Medium)
              .fontColor('#172621')
            Blank()
            Text(`${this.staleCount()} 条`)
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#B96A00')
          }
          .width('100%')
          Row() {
            Text('重复分享内容')
              .fontSize(14)
              .lineHeight(20)
              .fontWeight(FontWeight.Medium)
              .fontColor('#172621')
            Blank()
            Text(`${this.duplicateCount()} 条`)
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#5E5ADB')
          }
          .width('100%')
          Text('打开内容库中的「待整理」，逐个补充笔记、完成状态或归档。')
            .fontSize(13)
            .lineHeight(20)
            .fontColor('#5F7169')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(18)
        .backgroundColor('#FFFFFF')
        .borderRadius(24)
        .margin({ bottom: 18 })
      }
      .padding({ left: 20, right: 20 })
      .width('100%')
    }
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  private GuideRow(index: string, text: string) {
    Row({ space: 10 }) {
      Text(index)
        .width(22)
        .height(22)
        .textAlign(TextAlign.Center)
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor('#0E8A6B')
        .backgroundColor('#E3F2EC')
        .borderRadius(11)
      Text(text)
        .fontSize(13)
        .lineHeight(20)
        .fontColor('#3F524A')
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  private SettingsPage() {
    Scroll() {
      Column({ space: 14 }) {
        Column() {
          this.SectionTitle('设置与说明', '当前版本为本地单用户 MVP')
        }
        .padding({ top: 8 })

        Column({ space: 12 }) {
          Row() {
            Text('版本升级')
              .fontSize(18)
              .lineHeight(24)
              .fontWeight(FontWeight.Bold)
              .fontColor('#172621')
            Blank()
            Text(`v${this.currentVersion}`)
              .fontSize(12)
              .lineHeight(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#0E8A6B')
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .backgroundColor('#E3F2EC')
              .borderRadius(14)
          }
          .width('100%')

          Text('更新清单地址')
            .fontSize(13)
            .lineHeight(18)
            .fontColor('#5F7169')
          TextInput({
            placeholder: 'https://example.com/update-manifest.json',
            text: this.updateManifestUrl
          })
            .height(44)
            .fontSize(12)
            .fontColor('#3F524A')
            .placeholderColor('#93A39C')
            .caretColor('#0E8A6B')
            .backgroundColor('#F3F8F5')
            .borderRadius(14)
            .padding({ left: 14, right: 14 })
            .onChange((value: string) => {
              this.updateManifestUrl = value;
            })

          Row({ space: 10 }) {
            Button('保存地址')
              .layoutWeight(1)
              .height(46)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .backgroundColor('#E3F2EC')
              .fontColor('#0E8A6B')
              .borderRadius(23)
              .onClick(() => {
                this.saveUpdateManifestUrl();
              })
            Button(this.updateBusy ? '检查中…' : '检查更新')
              .layoutWeight(1)
              .height(46)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .backgroundColor('#0E8A6B')
              .fontColor('#FFFFFF')
              .borderRadius(23)
              .enabled(!this.updateBusy)
              .opacity(this.updateBusy ? 0.6 : 1)
              .onClick(() => {
                this.checkForUpdates();
              })
          }
          .width('100%')

          if (this.updateAvailable) {
            Column({ space: 8 }) {
              Text(`发现新版本 v${this.updateVersionName}`)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#172621')
              Text(this.updateReleaseNotes.length > 0 ? this.updateReleaseNotes : '本次更新包含功能优化与问题修复。')
                .fontSize(13)
                .lineHeight(20)
                .fontColor('#5F7169')
              Button(this.updateBusy ? '处理中…' : '下载并保存安装包')
                .width('100%')
                .height(44)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .backgroundColor('#0E8A6B')
                .fontColor('#FFFFFF')
                .borderRadius(22)
                .enabled(!this.updateBusy)
                .onClick(() => {
                  this.downloadUpdate();
                })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(14)
            .backgroundColor('#F3F8F5')
            .borderRadius(16)
          }

          if (this.updateStatus.length > 0) {
            Text(this.updateStatus)
              .fontSize(12)
              .lineHeight(18)
              .fontColor(this.updateStatusSuccess ? '#0B6B53' : '#8E352C')
              .width('100%')
              .padding(12)
              .backgroundColor(this.updateStatusSuccess ? '#E3F2EC' : '#FFF0ED')
              .borderRadius(14)
          }

          Text('安装包必须来自 HTTPS 地址并通过 SHA-256 校验；最终安装仍需用户在系统界面确认。')
            .fontSize(12)
            .lineHeight(17)
            .fontColor('#93A39C')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(18)
        .backgroundColor('#FFFFFF')
        .borderRadius(24)

        Column({ space: 12 }) {
          Text('如何收录')
            .fontSize(18)
            .lineHeight(24)
            .fontWeight(FontWeight.Bold)
            .fontColor('#172621')
          Column({ space: 10 }) {
            this.GuideRow('1', '在抖音精选、哔哩哔哩、小红书等应用点击「分享 → 系统分享 → 收藏夹精灵」。')
            this.GuideRow('2', '先复制视频分享文字或链接，回到首页点击「粘贴」。')
            this.GuideRow('3', '保存带二维码的截图，在首页点击「识别截图二维码」并选择图片。')
            this.GuideRow('4', '在电脑或二合一设备选中文字，通过系统划词菜单收藏（手机端暂不支持）。')
          }
          .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(18)
        .backgroundColor('#FFFFFF')
        .borderRadius(24)

        Column({ space: 10 }) {
          Text('自定义归类')
            .fontSize(18)
            .lineHeight(24)
            .fontWeight(FontWeight.Bold)
            .fontColor('#172621')
          Text('进入「内容库」，在搜索框下方输入名称并点击「新增归类」。新归类会持久化保存，并出现在筛选、统计和内容详情中。')
            .fontSize(13)
            .lineHeight(21)
            .fontColor('#3F524A')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(18)
        .backgroundColor('#FFFFFF')
        .borderRadius(24)

        Column({ space: 10 }) {
          Text('数据与隐私')
            .fontSize(18)
            .lineHeight(24)
            .fontWeight(FontWeight.Bold)
            .fontColor('#172621')
          Text('本版本只保存你主动分享的链接、标题和本地整理数据，不读取平台账号或平台私有收藏。数据仅保存在本机。')
            .fontSize(13)
            .lineHeight(21)
            .fontColor('#3F524A')
          Text('查看完整隐私政策')
            .fontSize(14)
            .lineHeight(20)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0E8A6B')
            .onClick(() => {
              this.openPrivacyPolicy();
            })
          Text('问题反馈')
            .fontSize(14)
            .lineHeight(20)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0E8A6B')
            .onClick(async () => {
              const context = getContext(this) as common.UIAbilityContext;
              try {
                await context.openLink('https://github.com/yyj7315/collection-genie/issues');
              } catch (error) {
                promptAction.showToast({ message: `无法打开问题反馈：${String(error)}` });
              }
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(18)
        .backgroundColor('#FFFFFF')
        .borderRadius(24)

        Column({ space: 10 }) {
          Text('原始分享诊断')
            .fontSize(18)
            .lineHeight(24)
            .fontWeight(FontWeight.Bold)
            .fontColor('#172621')
          Text(this.shareTestResult.length > 0 ? this.shareTestResult : '尚无系统分享数据。')
            .fontSize(12)
            .lineHeight(18)
            .fontColor('#5F7169')
            .width('100%')
            .padding(12)
            .backgroundColor('#F3F8F5')
            .borderRadius(12)
            .copyOption(CopyOptions.LocalDevice)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(18)
        .backgroundColor('#FFFFFF')
        .borderRadius(24)
        .margin({ bottom: 18 })
      }
      .padding({ left: 20, right: 20 })
      .width('100%')
    }
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  private BottomNavigation() {
    Column() {
      Row() {
        ForEach(['首页', '内容库', '统计', '我的'], (label: string, index: number) => {
          Column({ space: 3 }) {
            Image(
              index === 0 ? $r('app.media.nav_home') :
              index === 1 ? $r('app.media.nav_library') :
              index === 2 ? $r('app.media.nav_stats') :
              $r('app.media.nav_profile')
            )
              .width(18)
              .height(18)
              .objectFit(ImageFit.Contain)
              .fillColor(this.activeTab === index ? '#FFFFFF' : '#7C8D86')
            Text(label)
              .fontSize(10)
              .lineHeight(14)
              .fontWeight(this.activeTab === index ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.activeTab === index ? '#FFFFFF' : '#7C8D86')
          }
          .layoutWeight(1)
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.activeTab === index ? '#0E8A6B' : Color.Transparent)
          .borderRadius(26)
          .onClick(() => {
            this.activeTab = index;
          })
        }, (label: string) => label)
      }
      .width('100%')
      .height(62)
      .padding(4)
      .backgroundColor('#FFFFFF')
      .borderRadius(36)
      .border({ width: 1, color: '#E4ECE8' })
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 10, bottom: this.bottomSafeInset })
  }

  @Builder
  private DetailOverlay(item: CollectionItem) {
    Column() {
      Row({ space: 12 }) {
        Row() {
          Image($r('app.media.ic_back'))
            .width(18)
            .height(18)
            .objectFit(ImageFit.Contain)
        }
        .width(40)
        .height(40)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor('#FFFFFF')
        .borderRadius(20)
        .onClick(() => {
          this.closeDetail();
        })
        Column({ space: 2 }) {
          Text('内容详情')
            .fontSize(18)
            .lineHeight(24)
            .fontWeight(FontWeight.Bold)
            .fontColor('#172621')
          Text(item.source)
            .fontSize(12)
            .lineHeight(16)
            .fontColor('#5F7169')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        Blank()
        Text(this.detailStatus)
          .fontSize(12)
          .lineHeight(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0E8A6B')
          .padding({ left: 10, right: 10, top: 7, bottom: 7 })
          .backgroundColor('#E3F2EC')
          .borderRadius(14)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 14, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 14 }) {
          Text(item.title)
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .lineHeight(34)
            .fontColor('#172621')
            .width('100%')
          Text(item.author.length > 0 ? `作者：${item.author}` : '作者信息已隐藏')
            .fontSize(12)
            .lineHeight(16)
            .fontColor('#93A39C')
            .width('100%')

          Row({ space: 10 }) {
            Button() {
              Row({ space: 8 }) {
                Image($r('app.media.ic_play'))
                  .width(16)
                  .height(16)
                  .objectFit(ImageFit.Contain)
                Text('打开原视频')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
              }
              .alignItems(VerticalAlign.Center)
              .justifyContent(FlexAlign.Center)
            }
            .layoutWeight(1)
            .height(48)
            .padding(0)
            .backgroundColor('#0E8A6B')
            .borderRadius(24)
            .enabled(item.original_url.length > 0)
            .opacity(item.original_url.length > 0 ? 1 : 0.5)
            .onClick(() => {
              this.openOriginal(item);
            })
            Button() {
              Row({ space: 8 }) {
                Image($r('app.media.ic_link'))
                  .width(16)
                  .height(16)
                  .objectFit(ImageFit.Contain)
                Text('复制链接')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#0E8A6B')
              }
              .alignItems(VerticalAlign.Center)
              .justifyContent(FlexAlign.Center)
            }
            .layoutWeight(1)
            .height(48)
            .padding(0)
            .backgroundColor('#E3F2EC')
            .borderRadius(24)
            .enabled(item.original_url.length > 0)
            .opacity(item.original_url.length > 0 ? 1 : 0.5)
            .onClick(() => {
              this.copyLink(item);
            })
          }
          .width('100%')

          Column({ space: 10 }) {
            Text('归类')
              .fontSize(16)
              .lineHeight(22)
              .fontWeight(FontWeight.Bold)
              .fontColor('#172621')
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.editableCategories, (category: string) => {
                Text(category)
                  .fontSize(13)
                  .lineHeight(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.detailCategory === category ? '#FFFFFF' : '#3F524A')
                  .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                  .margin({ right: 8, bottom: 8 })
                  .backgroundColor(this.detailCategory === category ? '#0E8A6B' : '#F1F6F3')
                  .borderRadius(17)
                  .enabled(!this.detailUpdating)
                  .opacity(this.detailUpdating ? 0.65 : 1)
                  .onClick(() => {
                    this.setCategory(item, category);
                  })
              }, (category: string) => category)
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(18)
          .backgroundColor('#FFFFFF')
          .borderRadius(24)

          Column({ space: 10 }) {
            Text('状态')
              .fontSize(16)
              .lineHeight(22)
              .fontWeight(FontWeight.Bold)
              .fontColor('#172621')
            Row({ space: 8 }) {
              ForEach(['未看', '在看', '已完成'], (status: string) => {
                Text(status)
                  .fontSize(13)
                  .lineHeight(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.detailStatus === status ? '#FFFFFF' : '#3F524A')
                  .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                  .backgroundColor(this.detailStatus === status ? '#0E8A6B' : '#F1F6F3')
                  .borderRadius(17)
                  .enabled(!this.detailUpdating)
                  .opacity(this.detailUpdating ? 0.65 : 1)
                  .onClick(() => {
                    this.setStatus(item, status);
                  })
              }, (status: string) => status)
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(18)
          .backgroundColor('#FFFFFF')
          .borderRadius(24)

          Column({ space: 10 }) {
            Text('我的笔记')
              .fontSize(16)
              .lineHeight(22)
              .fontWeight(FontWeight.Bold)
              .fontColor('#172621')
            TextArea({ text: this.detailNotesDraft, placeholder: '记下为什么收藏，下次就不用重新判断。' })
              .height(88)
              .fontSize(14)
              .lineHeight(22)
              .fontColor('#172621')
              .placeholderColor('#93A39C')
              .caretColor('#0E8A6B')
              .backgroundColor('#F3F8F5')
              .borderRadius(16)
              .padding(14)
              .onChange((value: string) => {
                this.detailNotesDraft = value;
              })
            Button('保存笔记')
              .height(42)
              .padding({ left: 18, right: 18 })
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .backgroundColor('#E3F2EC')
              .fontColor('#0E8A6B')
              .borderRadius(21)
              .enabled(!this.detailUpdating)
              .onClick(() => {
                this.saveNotes(item);
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(18)
          .backgroundColor('#FFFFFF')
          .borderRadius(24)

          Column({ space: 9 }) {
            Row() {
              Text('标签')
                .fontSize(13)
                .lineHeight(18)
                .fontColor('#5F7169')
              Blank()
              Text(item.tags.replaceAll('|', ' · '))
                .fontSize(13)
                .lineHeight(18)
                .fontColor('#172621')
            }
            .width('100%')
            Row() {
              Text('收藏时间')
                .fontSize(13)
                .lineHeight(18)
                .fontColor('#5F7169')
              Blank()
              Text(this.formatDate(item.collect_time))
                .fontSize(13)
                .lineHeight(18)
                .fontColor('#172621')
            }
            .width('100%')
            Row() {
              Text('打开次数')
                .fontSize(13)
                .lineHeight(18)
                .fontColor('#5F7169')
              Blank()
              Text(`${item.open_count} 次`)
                .fontSize(13)
                .lineHeight(18)
                .fontColor('#172621')
            }
            .width('100%')
          }
          .width('100%')
          .padding(18)
          .backgroundColor('#FFFFFF')
          .borderRadius(24)

          Button(this.detailDeleteArmed ? '再次点击确认删除' : '删除本应用记录')
            .height(46)
            .width('100%')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .backgroundColor(this.detailDeleteArmed ? '#B4473B' : '#FBE8E5')
            .fontColor(this.detailDeleteArmed ? '#FFFFFF' : '#9C4035')
            .borderRadius(23)
            .onClick(() => {
              this.deleteCurrent();
            })
            .margin({ bottom: 28 })
        }
        .padding({ left: 20, right: 20, top: 4 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F2F7F4')
    .zIndex(10)
  }

  build() {
    Stack() {
      Column() {
        if (this.activeTab === 0) {
          this.HomePage()
        } else if (this.activeTab === 1) {
          this.LibraryPage()
        } else if (this.activeTab === 2) {
          this.StatsPage()
        } else {
          this.SettingsPage()
        }
        this.BottomNavigation()
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F2F7F4')

      if (this.selectedItem !== null) {
        this.DetailOverlay(this.selectedItem)
      }

    }
    .width('100%')
    .height('100%')
  }
}
