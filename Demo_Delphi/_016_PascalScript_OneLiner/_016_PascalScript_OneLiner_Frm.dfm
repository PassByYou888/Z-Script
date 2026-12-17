object _016_PascalScript_OneLiner_Form: T_016_PascalScript_OneLiner_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 016 - One-Liner Console'
  ClientHeight = 800
  ClientWidth = 1240
  Color = clBtnFace
  Constraints.MinHeight = 640
  Constraints.MinWidth = 1000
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
    Width = 1240
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object Start_Button: TButton
      Left = 8
      Top = 12
      Width = 230
      Height = 32
      Caption = 'Start debug session (F6)'
      TabOrder = 0
      OnClick = Start_ButtonClick
    end
    object Continue_Button: TButton
      Left = 248
      Top = 12
      Width = 200
      Height = 32
      Caption = 'Continue to end (F8)'
      TabOrder = 1
      OnClick = Continue_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 466
      Top = 20
      Width = 760
      Height = 21
      Caption = 'No session: the line runs on a fresh engine. Paused: it runs in the paused instance'
    end
  end
  object Line_Panel: TPanel
    Left = 0
    Top = 56
    Width = 1240
    Height = 52
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 1
    object Line_Edit: TEdit
      Left = 8
      Top = 8
      Width = 830
      Height = 29
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -16
      Font.Name = 'Consolas'
      Font.Style = []
      ParentFont = False
      TabOrder = 0
      Text = 'WriteLn(2 + 3 * 4)'
      OnKeyDown = Line_EditKeyDown
    end
    object Run_Line_Button: TButton
      Left = 846
      Top = 6
      Width = 180
      Height = 34
      Caption = 'Run line (Enter)'
      TabOrder = 1
      OnClick = Run_Line_ButtonClick
    end
    object Target_Label: TLabel
      Left = 1038
      Top = 12
      Width = 190
      Height = 21
      Caption = 'target: standalone'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 779
    Width = 1240
    Height = 21
    Panels = <
      item
        Width = 430
      end
      item
        Width = 370
      end
      item
        Width = 170
      end>
    SimplePanel = False
  end
  object History_Group: TGroupBox
    Left = 0
    Top = 108
    Width = 560
    Height = 671
    Align = alLeft
    Caption = ' console history '
    TabOrder = 3
    object History_View: TListView
      Left = 2
      Top = 23
      Width = 556
      Height = 646
      Align = alClient
      Columns = <
        item
          Caption = '#'
          Width = 40
        end
        item
          Caption = 'target'
          Width = 110
        end
        item
          Caption = 'line'
          Width = 190
        end
        item
          Caption = 'result'
          Width = 200
        end>
      ReadOnly = True
      RowSelect = True
      TabOrder = 0
    end
  end
  object Split_Left: TSplitter
    Left = 560
    Top = 108
    Width = 6
    Height = 671
    Align = alLeft
    Beveled = True
    Color = clBtnShadow
    ParentColor = False
  end
  object Work_Panel: TPanel
    Left = 566
    Top = 108
    Width = 674
    Height = 671
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 5
    object Output_Group: TGroupBox
      Left = 0
      Top = 445
      Width = 674
      Height = 226
      Align = alBottom
      Caption = ' session output '
      TabOrder = 0
      object Output_Memo: TMemo
        Left = 2
        Top = 23
        Width = 670
        Height = 201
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
      Top = 439
      Width = 674
      Height = 6
      Align = alBottom
      Beveled = True
      Color = clBtnShadow
      ParentColor = False
    end
    object Context_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 674
      Height = 439
      Align = alClient
      Caption = ' paused frame '
      TabOrder = 2
      object Context_Memo: TMemo
        Left = 2
        Top = 23
        Width = 670
        Height = 414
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
  end
  object Ui_Timer: TTimer
    Interval = 40
    OnTimer = Ui_TimerTimer
    Left = 24
    Top = 640
  end
end
