import { CandidateCell, KeyboardCommand } from '../KeyboardTypes';
import {
  CANDIDATE_BG,DIVIDING_LINE,
  FUNCTION_BG,KEY_BG,KEY_COLOR,KEY_PRESSED,KEY_SEPARATOR,
  PANEL_BG,SIDE_KEY_SEPARATOR
} from '../KeyboardTheme';
import {
  CANDIDATE_PANEL_COLUMNS, CANDIDATE_PANEL_ROWS, CANDIDATE_PANEL_SIDE_WIDTH
} from '../PanelMetrics';
import { SideIconKey, SideTextKey } from './SideKeys';

// 候选栏：横向滑动选词 + 右侧操作键（引擎候选为展开键，联想词为关闭键）
@Component
export struct CandidateBar {
  @Prop candidates: string[] = [];
  @Prop pageNo: number = 0;
  @Prop candidateFontSize: number = 24;
  @Prop candidatesFromEngine: boolean = true;
  // 单手左手贴左时操作键移到候选栏开头
  @Prop arrowAtStart: boolean = false;
  onCandidate: (index: number) => void = () => {};
  onLongPress: (index: number) => void = () => {};
  onExpand: () => void = () => {};
  onClearAssociates: () => void = () => {};

  build() {
    Row() {
      if (this.arrowAtStart) {
        this.sideButton()
      }
      List() {
        ForEach(this.candidates, (candidate: string, index: number) => {
          ListItem() {
            Text(candidate)
              .fontSize(this.candidateFontSize)
              .fontColor(KEY_COLOR)
              .height('100%')
              .padding({ left: 10, right: 10 })
              .gesture(
                GestureGroup(GestureMode.Exclusive,
                  LongPressGesture({ repeat: false, duration: 400 })
                    .onAction(() => this.onLongPress(index)),
                  TapGesture()
                    .onAction(() => this.onCandidate(index))
                )
              )
          }
        }, (candidate: string, index: number) => `${this.pageNo}-${index}-${candidate}`)
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .alignListItem(ListItemAlign.Start)
      .layoutWeight(1)

      if (!this.arrowAtStart) {
        this.sideButton()
      }
    }
    .width('100%')
    .height(42)
    .padding({
      left: this.arrowAtStart ? 0 : 12,
      right: this.arrowAtStart ? 12 : 0
    })
    .backgroundColor(CANDIDATE_BG)
  }

  @Builder
  sideButton() {
    if (this.candidatesFromEngine) {
      this.expandButton()
    } else {
      this.clearButton()
    }
  }

  @Builder
  expandButton() {
    Row() {
      Image($r('app.media.ic_menu_arrow_down'))
        .width(20)
        .height(20)
        .objectFit(ImageFit.Contain)
        .fillColor(KEY_COLOR)
    }
    .width(48)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => this.onExpand())
  }

  @Builder
  clearButton() {
    Row() {
      Image($r('app.media.ic_menu_close'))
        .width(24)
        .height(24)
        .objectFit(ImageFit.Contain)
        .fillColor(KEY_COLOR)
    }
    .width(48)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => this.onClearAssociates())
  }
}

// 展开候选面板：
// 左列候选拼音（九键）+ 中间整屏候选网格 + 右列 删除/重输/上翻/下翻/返回。
// 滚动翻页与滚到底续取都在组件内处理，页面只负责打开/关闭和向引擎续取候选
@Component
export struct CandidateExpandPanel {
  @Prop candidates: string[] = [];
  @Prop pinyinList: string[] = [];
  // 乱序17关闭「显示拼音选择」时，展开候选面板也不显示左侧拼音列
  @Prop showPinyin: boolean = true;
  @Prop candidateFontSize: number = 24;
  @Prop isLastPage: boolean = true;
  // 编码变化时递增，网格回到顶部
  @Prop @Watch('onResetToken') resetToken: number = 0;
  onCandidate: (index: number) => void = () => {
  };
  onCandidateLongPress: (index: number) => void = () => {
  };
  onPinyin: (index: number) => void = () => {
  };
  // 向引擎再取一批候选
  onLoadMore: () => void = () => {
  };
  onDeleteTouch: (event: TouchEvent) => void = () => {
  };
  onReset: () => void = () => {
  };
  onCollapse: () => void = () => {
  };

  private scroller: Scroller = new Scroller();
  @State pressedIndices: number[] = [];
  @State gridWidth: number = 0;
  @State gridHeight: number = 0;
  @State contentHeight: number = 0;
  // 续取候选后待执行的一屏滚动，等内容高度测量更新后再滚，避免滚动范围还是旧的
  private pendingGrowScroll: boolean = false;
  // 续取一批候选尚未排版完成，避免滚动事件连续触发重复续取
  private loadingMore: boolean = false;

  onResetToken(): void {
    this.pendingGrowScroll = false;
    this.loadingMore = false;
    this.pressedIndices = [];
    this.scroller.scrollEdge(Edge.Top);
  }

  build() {
    Row() {
      if (this.showPinyin && this.pinyinList.length > 0) {
        Column() {
          List() {
            ForEach(this.pinyinList, (item: string, index: number) => {
              ListItem() {
                Text(item)
                  .fontSize(15)
                  .fontColor(KEY_COLOR)
                  .width('100%')
                  .height(36)
                  .textAlign(TextAlign.Center)
                  .onClick(() => this.onPinyin(index))
              }
            }, (item: string, index: number) => `expand-pinyin-${index}-${item}`)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .divider({ strokeWidth: 0.5, color: KEY_SEPARATOR })
        }
        .width(CANDIDATE_PANEL_SIDE_WIDTH)
        .height('100%')
        .backgroundColor(FUNCTION_BG)
      }

      Scroll(this.scroller) {
        Column() {
          ForEach(this.candidateRows(), (row: CandidateCell[], rowIndex: number) => {
            Row() {
              ForEach(row, (cell: CandidateCell, colIndex: number) => {
                Text(this.candidates[cell.index])
                  .fontSize(this.candidateFontSize)
                  .fontColor(KEY_COLOR)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                  .height(this.rowHeight())
                  .textAlign(TextAlign.Center)
                  .backgroundColor(this.pressedIndices.indexOf(cell.index) >= 0 ? KEY_PRESSED : KEY_BG)
                  .border({
                    width: { right: colIndex === row.length - 1 ? 0 : 0.5, bottom: 0.5 },
                    color: DIVIDING_LINE
                  })
                  .onTouch((event: TouchEvent) => this.trackPress(cell.index, event))
                  .gesture(
                    GestureGroup(GestureMode.Exclusive,
                      LongPressGesture({ repeat: false, duration: 400 })
                        .onAction(() => {
                          this.releasePress(cell.index);
                          this.onCandidateLongPress(cell.index);
                        }),
                      TapGesture()
                        .onAction(() => {
                          this.releasePress(cell.index);
                          this.onCandidate(cell.index);
                        })
                    )
                  )
              }, (cell: CandidateCell) => `expand-cell-${cell.index}-${this.candidates[cell.index]}`)
            }
            .width('100%')
            .height(this.rowHeight())
          }, (row: CandidateCell[], rowIndex: number) => `expand-row-${rowIndex}-${row.length}-${row[0].index}`)
        }
        .width('100%')
        .onAreaChange((oldArea: Area, newArea: Area) => {
          const height: number = Number(newArea.height);
          const grown: boolean = height > Number(oldArea.height) + 0.5;
          if (height > 0 && height !== this.contentHeight) {
            this.contentHeight = height;
          }
          // 续取的一批已经排好版，这时滚动范围才是新的
          if (grown) {
            this.loadingMore = false;
            if (this.pendingGrowScroll) {
              setTimeout(() => {
                this.flushPendingGrowScroll();
              }, 0);
            }
          }
        })
      }
      .layoutWeight(1)
      .height('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .backgroundColor(KEY_BG)
      .onDidScroll((xOffset: number, yOffset: number) => {
        // 回调参数是每帧滚动增量，绝对位置要以 Scroller 为准；滑到接近底部自动续取
        this.maybeLoadMore();
      })
      .onScrollStop(() => {
        this.maybeLoadMore();
      })
      .onAreaChange((oldArea: Area, newArea: Area) => {
        const width: number = Number(newArea.width);
        const height: number = Number(newArea.height);
        if (width > 0 && width !== this.gridWidth) {
          this.gridWidth = width;
        }
        if (height > 0 && height !== this.gridHeight) {
          this.gridHeight = height;
        }
      })

      // 右侧功能列对齐 iOS：方形无缝键，0.5 间隔露出分隔底色
      // 返回放第一格，与候选栏右上角的展开入口同位置（哪里进哪里出），也避免误触删除
      Column({ space: 0.5 }) {
        SideTextKey({ label: '返回', flush: true, onTap: () => this.onCollapse() })
        SideIconKey({
          icon: $r('app.media.sdk_skb_key_delete_icon'),
          deleteMode: true,
          flush: true,
          onTouchKey: (event: TouchEvent) => this.onDeleteTouch(event)
        })
        SideTextKey({ label: '重输', flush: true, onTap: () => this.onReset() })
        // 上翻/下翻始终可点：到顶/到底时点击只是滚不动
        SideIconKey({ icon: $r('app.media.ic_menu_arrow_up'), flush: true, onTap: () => this.pageUp() })
        SideIconKey({ icon: $r('app.media.ic_menu_arrow_down'), flush: true, onTap: () => this.pageDown() })
      }
      .width(CANDIDATE_PANEL_SIDE_WIDTH)
      .height('100%')
      .backgroundColor(SIDE_KEY_SEPARATOR)
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .backgroundColor(PANEL_BG)
  }

  private pageUp(): void {
    this.scroller.scrollBy(0, -this.viewportHeight());
  }

  // 还有内容就滚一屏；已到底且引擎还有候选就续取一批，排版完再滚一屏
  private pageDown(): void {
    const remaining: number = this.loadedHeight() - this.viewportHeight() - this.offsetY();
    if (remaining > 0.5) {
      this.scroller.scrollBy(0, this.viewportHeight());
      return;
    }
    if (!this.isLastPage) {
      this.loadMore();
      this.pendingGrowScroll = true;
      setTimeout(() => {
        this.flushPendingGrowScroll();
      }, 50);
    }
  }

  private loadMore(): void {
    if (this.isLastPage || this.loadingMore) {
      return;
    }
    this.loadingMore = true;
    this.onLoadMore();
    // 排版完成后会在内容高度变化时解除，这里只是兜底
    setTimeout(() => {
      this.loadingMore = false;
    }, 300);
  }

  // 滑到离底部不到一行时自动续取，候选才能一路滑下去（iOS 在 scrollViewDidScroll 里 loadMore）
  private maybeLoadMore(): void {
    if (this.isLastPage || this.loadingMore) {
      return;
    }
    const bottom: number = this.offsetY() + this.viewportHeight();
    if (bottom < this.loadedHeight() - this.rowHeight()) {
      return;
    }
    this.loadMore();
  }

  private flushPendingGrowScroll(): void {
    if (!this.pendingGrowScroll) {
      return;
    }
    this.pendingGrowScroll = false;
    this.scroller.scrollBy(0, this.viewportHeight());
  }

  private viewportHeight(): number {
    return this.gridHeight > 0 ? this.gridHeight : CANDIDATE_PANEL_ROWS * 46;
  }

  private loadedHeight(): number {
    if (this.contentHeight > 0) {
      return this.contentHeight;
    }
    return this.candidateRows().length * this.rowHeight();
  }

  private offsetY(): number {
    const offset = this.scroller.currentOffset();
    return offset === undefined ? 0 : offset.yOffset;
  }

  private trackPress(index: number, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      if (this.pressedIndices.indexOf(index) < 0) {
        this.pressedIndices = this.pressedIndices.concat(index);
      }
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.releasePress(index);
    }
  }

  private releasePress(index: number): void {
    const next: number[] = [];
    for (const value of this.pressedIndices) {
      if (value !== index) {
        next.push(value);
      }
    }
    this.pressedIndices = next;
  }

  // 网格排布对齐 iOS YYICandidateCollectionViewLayout：按 4 列基准宽给每格定列跨度，装满 4 列换行
  private candidateRows(): CandidateCell[][] {
    // iOS 的 itemWidth 已扣掉 3 条 0.5 的分隔线
    const columnWidth: number = (this.candidateGridWidth() - 1.5) / CANDIDATE_PANEL_COLUMNS;
    const rows: CandidateCell[][] = [];
    let row: CandidateCell[] = [];
    let used: number = 0;
    for (let index = 0; index < this.candidates.length; index++) {
      const cell: CandidateCell = { index: index, span: this.candidateSpan(this.candidates[index], columnWidth) };
      if (used + cell.span > CANDIDATE_PANEL_COLUMNS) {
        rows.push(row);
        row = [];
        used = 0;
      }
      row.push(cell);
      used += cell.span;
    }
    if (row.length > 0) {
      rows.push(row);
    }
    return rows;
  }

  // 不超过 1 列宽占 1 列，不超过 2 列宽占 2 列，更长的独占一行（与 iOS 的三档一致）
  private candidateSpan(text: string, columnWidth: number): number {
    const width: number = this.candidateCellWidth(text);
    if (width <= columnWidth) {
      return 1;
    }
    return width <= columnWidth * 2 ? 2 : CANDIDATE_PANEL_COLUMNS;
  }

  // 格宽按文字宽度估算。iOS 量完 boundingRect 加 26，那是给文字左右留的内边距；
  // 这里文字在整格里居中，留 16 就够，两个常用字也能在 360vp 屏上排满 4 列
  private candidateCellWidth(text: string): number {
    let units: number = 0;
    for (let i = 0; i < text.length; i++) {
      units += text.charCodeAt(i) > 0xFF ? 1 : 0.55;
    }
    return Math.round(units * this.candidateFontSize + 16);
  }

  private candidateGridWidth(): number {
    if (this.gridWidth > 0) {
      return this.gridWidth;
    }
    // 首帧还没有测量值：桌面宽 360 扣掉左列（显示拼音列时）与右侧按键列
    const leftWidth: number = this.showPinyin && this.pinyinList.length > 0 ? CANDIDATE_PANEL_SIDE_WIDTH : 0;
    return 360 - leftWidth - CANDIDATE_PANEL_SIDE_WIDTH;
  }

  // 行高按可见行数均分面板高度，与 iOS 的 bounds.height / kRowCount 相同
  private rowHeight(): number {
    if (this.gridHeight <= 0) {
      return 46;
    }
    return Math.floor(this.gridHeight / CANDIDATE_PANEL_ROWS * 100) / 100;
  }
}
