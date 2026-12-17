object _009_PascalScript_Watch_Form: T_009_PascalScript_Watch_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 009 - Watch and Evaluate'
  ClientHeight = 720
  ClientWidth = 1180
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
  OnShow = FormShow
  PixelsPerInch = 96
  TextHeight = 21
  object Source_Group: TGroupBox
    Left = 0
    Top = 56
    Width = 560
    Height = 474
    Align = alLeft
    Caption = ' script '
    TabOrder = 2
    object Source_Memo: TMemo
      Left = 2
      Top = 23
      Width = 556
      Height = 449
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
  object Split_1: TSplitter
    Left = 560
    Top = 56
    Width = 6
    Height = 474
    Align = alLeft
    Beveled = True
    Color = clBtnShadow
    ParentColor = False
  end
  object Right_Panel: TPanel
    Left = 566
    Top = 56
    Width = 614
    Height = 474
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 3
    object Watch_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 614
      Height = 250
      Align = alTop
      Caption = ' watch - expressions evaluated while the script is paused '
      TabOrder = 0
      object Watch_View: TListView
        Left = 2
        Top = 23
        Width = 610
        Height = 225
        Align = alClient
        Columns = <
          item
            Caption = 'Expression'
            Width = 320
          end
          item
            Caption = 'Value'
            Width = 260
          end>
        GridLines = True
        ReadOnly = True
        RowSelect = True
        TabOrder = 0
        ViewStyle = vsReport
      end
    end
    object Split_H: TSplitter
      Left = 0
      Top = 250
      Width = 614
      Height = 6
      Align = alTop
      Beveled = True
      Color = clBtnShadow
      ParentColor = False
    end
    object Locals_Group: TGroupBox
      Left = 0
      Top = 256
      Width = 614
      Height = 218
      Align = alClient
      Caption = ' locals at pause '
      TabOrder = 2
      object Locals_View: TListView
        Left = 2
        Top = 23
        Width = 610
        Height = 193
        Align = alClient
        Columns = <
          item
            Caption = 'Variable'
            Width = 180
          end
          item
            Caption = 'Type'
            Width = 120
          end
          item
            Caption = 'Value'
            Width = 300
          end>
        GridLines = True
        ReadOnly = True
        RowSelect = True
        TabOrder = 0
        ViewStyle = vsReport
      end
    end
  end
  object Tool_Panel: TPanel
    Left = 0
    Top = 0
    Width = 1180
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object Run_Button: TButton
      Left = 8
      Top = 12
      Width = 104
      Height = 32
      Caption = 'Run (F9)'
      TabOrder = 0
      OnClick = Run_ButtonClick
    end
    object Continue_Button: TButton
      Left = 120
      Top = 12
      Width = 150
      Height = 32
      Caption = 'Continue (F10)'
      TabOrder = 1
      OnClick = Continue_ButtonClick
    end
    object Eval_Button: TButton
      Left = 278
      Top = 12
      Width = 120
      Height = 32
      Caption = 'Evaluate'
      TabOrder = 2
      OnClick = Eval_ButtonClick
    end
    object Assign_Button: TButton
      Left = 406
      Top = 12
      Width = 130
      Height = 32
      Caption = 'Set Value'
      TabOrder = 3
      OnClick = Assign_ButtonClick
    end
    object Expr_Edit: TEdit
      Left = 544
      Top = 14
      Width = 380
      Height = 29
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -16
      Font.Name = 'Consolas'
      Font.Style = []
      ParentFont = False
      TabOrder = 4
      Text = 'i'
    end
    object Hint_Label: TLabel
      Left = 932
      Top = 20
      Width = 240
      Height = 21
      Caption = 'Evaluate: expr   Set Value: name = expr'
    end
  end
  object Output_Group: TGroupBox
    Left = 0
    Top = 530
    Width = 1180
    Height = 169
    Align = alBottom
    Caption = ' output '
    TabOrder = 4
    object Output_Memo: TMemo
      Left = 2
      Top = 23
      Width = 1176
      Height = 144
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
        Width = 120
      end>
    SimplePanel = False
  end
  object Ui_Timer: TTimer
    Interval = 40
    OnTimer = Ui_TimerTimer
    Left = 24
    Top = 640
  end
end
