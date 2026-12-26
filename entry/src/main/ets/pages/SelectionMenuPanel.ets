import { emitter } from '@kit.BasicServicesKit';
import { SELECTION_COLLECT_EVENT } from '../selectionextability/SelectionModel';

@Entry
@Component
struct SelectionMenuPanel {
  @StorageProp('selectionPayloadText') selectedText: string = '';

  private previewText(): string {
    const oneLine = this.selectedText.replace(/\s+/g, ' ').trim();
    return oneLine.length > 34 ? `${oneLine.substring(0, 34)}…` : oneLine;
  }

  build() {
    Row({ space: 12 }) {
      Column({ space: 3 }) {
        Text('收藏夹精灵')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#172621')
        Text(this.previewText().length > 0 ? this.previewText() : '收藏选中的内容')
          .fontSize(11)
          .fontColor('#5F7169')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button('收藏')
        .height(38)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .backgroundColor('#0E8A6B')
        .fontColor('#FFFFFF')
        .onClick(() => {
          emitter.emit(SELECTION_COLLECT_EVENT);
        })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 14, right: 12, top: 8, bottom: 8 })
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E4ECE8' })
    .borderRadius(16)
  }
}
