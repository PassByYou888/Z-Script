object _004_PascalScript_Debugger_Form: T_004_PascalScript_Debugger_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 004 - Step Debugger'
  ClientHeight = 780
  ClientWidth = 1240
  Color = clBtnFace
  Constraints.MinHeight = 560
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
  PixelsPerInch = 96
  TextHeight = 21
  object Source_Memo: TMemo
    Left = 0
    Top = 56
    Width = 720
    Height = 551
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
  object Right_Panel: TPanel
    Left = 720
    Top = 56
    Width = 520
    Height = 551
    Align = alRight
    BevelOuter = bvNone
    TabOrder = 1
    object Stack_Group: TGroupBox
      Left = 0
      Top = 370
      Width = 520
      Height = 181
      Align = alClient
      Caption = ' Call stack '
      TabOrder = 0
      object Stack_View: TListView
        Left = 2
        Top = 23
        Width = 516
        Height = 156
        Align = alClient
        Columns = <
          item
            Caption = 'Level'
            Width = 60
          end
          item
            Caption = 'Method'
            Width = 260
          end
          item
            Caption = 'Line'
            Width = 70
          end>
        GridLines = True
        ReadOnly = True
        RowSelect = True
        TabOrder = 0
        ViewStyle = vsReport
      end
    end
    object Locals_Group: TGroupBox
      Left = 0
      Top = 130
      Width = 520
      Height = 240
      Align = alTop
      Caption = ' Locals '
      TabOrder = 1
      object Locals_View: TListView
        Left = 2
        Top = 23
        Width = 516
        Height = 215
        Align = alClient
        Columns = <
          item
            Caption = 'Name'
            Width = 140
          end
          item
            Caption = 'Type'
            Width = 100
          end
          item
            Caption = 'Value'
            Width = 250
          end>
        GridLines = True
        ReadOnly = True
        RowSelect = True
        TabOrder = 0
        ViewStyle = vsReport
      end
    end
    object Break_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 520
      Height = 130
      Align = alTop
      Caption = ' Breakpoints '
      TabOrder = 2
      object Break_List: TListBox
        Left = 2
        Top = 23
        Width = 516
        Height = 105
        Align = alClient
        ItemHeight = 21
        TabOrder = 0
      end
    end
  end
  object Output_Splitter: TSplitter
    Left = 0
    Top = 607
    Width = 1240
    Height = 6
    Align = alBottom
    AutoSnap = False
    MinSize = 80
  end
  object Output_Memo: TMemo
    Left = 0
    Top = 613
    Width = 1240
    Height = 148
    Align = alBottom
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -16
    Font.Name = 'Consolas'
    Font.Style = []
    ParentFont = False
    ReadOnly = True
    ScrollBars = ssBoth
    TabOrder = 3
    WordWrap = False
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 761
    Width = 1240
    Height = 19
    Panels = <
      item
        Width = 520
      end
      item
        Width = 240
      end
      item
        Width = 180
      end
      item
        Width = 140
      end>
    SimplePanel = False
  end
  object Tool_Panel: TPanel
    Left = 0
    Top = 0
    Width = 1240
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 5
    object Run_Button: TButton
      Left = 12
      Top = 10
      Width = 190
      Height = 36
      Caption = 'Run / Continue (F9)'
      TabOrder = 0
      OnClick = Run_ButtonClick
    end
    object Step_Into_Button: TButton
      Left = 210
      Top = 10
      Width = 130
      Height = 36
      Caption = 'Step Into (F11)'
      TabOrder = 1
      OnClick = Step_Into_ButtonClick
    end
    object Step_Over_Button: TButton
      Left = 348
      Top = 10
      Width = 130
      Height = 36
      Caption = 'Step Over (F10)'
      TabOrder = 2
      OnClick = Step_Over_ButtonClick
    end
    object Step_Out_Button: TButton
      Left = 486
      Top = 10
      Width = 150
      Height = 36
      Caption = 'Step Out (S+F11)'
      TabOrder = 3
      OnClick = Step_Out_ButtonClick
    end
    object Break_Button: TButton
      Left = 644
      Top = 10
      Width = 186
      Height = 36
      Caption = 'Toggle Break (F8)'
      TabOrder = 4
      OnClick = Break_ButtonClick
    end
    object Clear_Break_Button: TButton
      Left = 838
      Top = 10
      Width = 130
      Height = 36
      Caption = 'Clear Breaks'
      TabOrder = 5
      OnClick = Clear_Break_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 980
      Top = 18
      Width = 248
      Height = 21
      Alignment = taRightJustify
      Anchors = [akTop, akRight]
      AutoSize = False
      Caption = 'tree-walk debugger'
      ExplicitLeft = 1020
    end
  end
  object Ui_Timer: TTimer
    Interval = 40
    OnTimer = Ui_TimerTimer
    Left = 48
    Top = 160
  end
  object Auto_Close_Timer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = Auto_Close_TimerTimer
    Left = 48
    Top = 216
  end
end
