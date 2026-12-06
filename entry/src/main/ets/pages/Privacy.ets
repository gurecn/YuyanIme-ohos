import { PageHeader } from '../components/PageHeader';

const PAGE_BG: string = '#F5F5F5';
const CARD_BG: string = '#FFFFFF';
const TITLE_COLOR: string = '#131415';
const BODY_COLOR: string = '#333333';
const MUTED_COLOR: string = '#888888';

@Entry
@Component
struct Privacy {
  build() {
    Column() {
      PageHeader({ title: '隐私政策', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column({ space: 10 }) {
          Text('语燕输入法隐私政策')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(TITLE_COLOR)
            .width('100%')
          Text('更新日期：2026年8月29日 · 开发者：王莹')
            .fontSize(12)
            .fontColor(MUTED_COLOR)
            .width('100%')

          this.body('欢迎使用语燕输入法（以下简称“本输入法”）。本输入法是一款移动端输入法软件，由王莹提供。' +
            '我们深知用户隐私的重要性，并严格遵守最小、必要原则进行开发。本输入法不提供注册功能，无需登录即可使用全部功能。')

          this.heading('一、我们使用的系统能力及用途')
          this.body('为确保输入法正常提供服务，语燕输入法仅在必要时使用以下系统能力。所有数据均仅在本地设备端使用，' +
            '不会用于任何数据搜集或上传。')
          this.body('1. 应用沙箱存储\n用于保存键盘布局、候选词字号等设置项，以及本地词库与用户词频。' +
            '上述数据仅保存在当前设备的应用沙箱内，不会上传到任何服务器。')
          this.body('2. 系统输入法接口\n在您于输入框中打字时，由系统输入法框架将候选词与上屏文字送入当前输入框。' +
            '本输入法不读取、不保存输入框中的其他内容。')
          this.body('3. 键盘反馈\n仅在您开启按键音量后播放按键音效，该能力仅调用系统音频播放与音量控制，不涉及音频录制。')

          this.heading('二、我们的承诺')
          this.body('语燕输入法不搜集、不上传、不分析用户的任何个人信息或输入内容。本应用不联网，也不申请网络权限，' +
            '所有数据仅在本地设备处理，请您放心使用。')

          this.heading('三、权限管理')
          this.body('本输入法不申请位置、通讯录、相机、麦克风、相册等敏感权限。以上系统能力均可在您设备的“设置”中手动关闭，' +
            '关闭后仅会影响其对应的关联功能（如关闭按键音量后按键音效将消失），但语燕输入法不会因此停止提供服务，' +
            '您仍可正常打字使用。')

          this.body('本政策自发布之日起生效，后续如有更新将在此页面公布。')
        }
        .width('100%')
        .padding(16)
        .backgroundColor(CARD_BG)
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }

  @Builder
  heading(title: string) {
    Text(title)
      .fontSize(14)
      .fontWeight(FontWeight.Medium)
      .fontColor(TITLE_COLOR)
      .width('100%')
      .margin({ top: 6 })
  }

  @Builder
  body(text: string) {
    Text(text)
      .fontSize(13)
      .fontColor(BODY_COLOR)
      .lineHeight(21)
      .width('100%')
      .textAlign(TextAlign.Start)
  }
}
