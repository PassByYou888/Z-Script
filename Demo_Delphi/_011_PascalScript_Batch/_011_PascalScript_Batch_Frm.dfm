object _011_PascalScript_Batch_Form: T_011_PascalScript_Batch_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 011 - Script Corpus Audit'
  ClientHeight = 720
  ClientWidth = 1180
  Color = clBtnFace
  Constraints.MinHeight = 560
  Constraints.MinWidth = 980
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -16
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  OldCreateOrder = False
  Position = poScreenCenter
  OnClose = FormClose
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnKeyDown = FormKeyDown
  OnShow = FormShow
  PixelsPerInch = 96
  TextHeight = 21
  object Tool_Panel: TPanel
    Left = 0
    Top = 0
    Width = 1180
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object Start_Button: TButton
      Left = 8
      Top = 12
      Width = 150
      Height = 32
      Caption = 'Run audit (F9)'
      TabOrder = 0
      OnClick = Start_ButtonClick
    end
    object Stop_Button: TButton
      Left = 168
      Top = 12
      Width = 130
      Height = 32
      Caption = 'Stop (F10)'
      TabOrder = 1
      OnClick = Stop_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 316
      Top = 20
      Width = 780
      Height = 21
      Caption = 'Every script in the corpus is loaded, syntax-checked and run in its own engine'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 699
    Width = 1180
    Height = 21
    Panels = <
      item
        Width = 420
      end
      item
        Width = 380
      end
      item
        Width = 140
      end>
    SimplePanel = False
  end
  object Output_Group: TGroupBox
    Left = 0
    Top = 493
    Width = 1180
    Height = 200
    Align = alBottom
    Caption = ' engine output of the last script '
    TabOrder = 1
    object Output_Memo: TMemo
      Left = 2
      Top = 23
      Width = 1176
      Height = 175
      Align = alClient
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -16
      Font.Name = 'Consolas'
      Font.Style = []
      ParentFont = False
      ReadOnly = True
      ScrollBars = ssBoth
      TabOrder = 0
      WordWrap = False
    end
  end
  object Split_Out: TSplitter
    Left = 0
    Top = 487
    Width = 1180
    Height = 6
    Align = alBottom
    Beveled = True
    Color = clBtnShadow
    ParentColor = False
  end
  object Results_Group: TGroupBox
    Left = 0
    Top = 56
    Width = 1180
    Height = 431
    Align = alClient
    Caption = ' corpus audit '
    TabOrder = 3
    object Results_View: TListView
      Left = 2
      Top = 23
      Width = 1176
      Height = 406
      Align = alClient
      Columns = <
        item
          Caption = '#'
          Width = 46
        end
        item
          Caption = 'script'
          Width = 260
        end
        item
          Caption = 'syntax'
          Width = 80
        end
        item
          Caption = 'run'
          Width = 70
        end
        item
          Caption = 'ms'
          Width = 70
        end
        item
          Caption = 'note'
          Width = 600
        end>
      ReadOnly = True
      RowSelect = True
      TabOrder = 0
    end
  end
  object Ui_Timer: TTimer
    Interval = 40
    OnTimer = Ui_TimerTimer
    Left = 24
    Top = 632
  end
end
