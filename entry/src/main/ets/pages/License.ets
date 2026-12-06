import { PageHeader } from '../components/PageHeader';

const PAGE_BG: string = '#F5F5F5';
const CARD_BG: string = '#FFFFFF';
const TITLE_COLOR: string = '#131415';
const BODY_COLOR: string = '#333333';

// BSD-3-Clause 协议全文，与仓库 LICENSE 保持一致
const LICENSE_TEXT: string = 'Copyright (c) 2026, 王莹\n' +
  'All rights reserved.\n\n' +
  'Redistribution and use in source and binary forms, with or without\n' +
  'modification, are permitted provided that the following conditions are\n' +
  'met:\n\n' +
  '  * Redistributions of source code must retain the above copyright\n' +
  '    notice, this list of conditions and the following disclaimer.\n\n' +
  '  * Redistributions in binary form must reproduce the above copyright\n' +
  '    notice, this list of conditions and the following disclaimer in\n' +
  '    the documentation and/or other materials provided with the\n' +
  '    distribution.\n\n' +
  '  * Neither the name of the copyright holder nor the names of its\n' +
  '    contributors may be used to endorse or promote products derived\n' +
  '    from this software without specific prior written permission.\n\n' +
  'THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS\n' +
  '"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT\n' +
  'LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR\n' +
  'A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT\n' +
  'HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,\n' +
  'SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT\n' +
  'LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,\n' +
  'DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY\n' +
  'THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT\n' +
  '(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE\n' +
  'OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.';

@Entry
@Component
struct License {
  build() {
    Column() {
      PageHeader({ title: '开源协议', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column({ space: 12 }) {
          Text('BSD-3-Clause')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(TITLE_COLOR)
            .width('100%')

          Text(LICENSE_TEXT)
            .fontSize(13)
            .fontColor(BODY_COLOR)
            .lineHeight(21)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
        .width('100%')
        .padding(16)
        .backgroundColor(CARD_BG)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }
}
