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
          this.heading('一、我们获取的权限及用途')
          this.body('语燕输入法仅在您主动开启相关功能时申请必要权限，所有数据均仅在本机处理，不会用于任何数据搜集或上传。')
          this.body('剪贴板读取权限（READ_PASTEBOARD）\n' +
            '用于实现剪贴板历史与快捷粘贴。该权限默认不申请，仅在您于「设置 → 剪贴板」中开启「记录剪贴板历史」时向您申请；' +
            '未开启时，键盘仍可在剪贴板面板中点击系统「粘贴」按钮，在您每次点击时单次读取剪贴板内容。')
          this.heading('二、本地数据与删除')
          this.body('本输入法会将键盘布局、候选词字号等设置项，以及常用语、剪贴板历史、本地词库与用户词频保存在当前设备的应用沙箱内，' +
            '不会上传到任何服务器；剪贴板历史可在应用内随时删除或清空，卸载应用后上述数据一并删除。')
          this.heading('三、我们的承诺')
          this.body('语燕输入法不搜集、不上传、不分析用户的任何个人信息或输入内容。本应用不提供注册功能，' +
            '未申请网络权限，不申请麦克风、相机、位置、通讯录、相册等权限。')
          this.heading('四、权限管理')
          this.body('剪贴板权限可在应用内「设置 → 剪贴板」关闭，也可在系统设置的权限管理中撤销；撤销后仅影响剪贴板历史功能，' +
            '语燕输入法不会因此停止提供服务，您仍可正常打字使用。')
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
