object _008_PascalScript_Threading_Form: T_008_PascalScript_Threading_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 008 - Threaded Run and Cancel'
  ClientHeight = 640
  ClientWidth = 1040
  Color = clBtnFace
  Constraints.MinHeight = 520
  Constraints.MinWidth = 900
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -16
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  OldCreateOrder = False
  Position = poScreenCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnKeyDown = FormKeyDown
  OnShow = FormShow
  PixelsPerInch = 96
  TextHeight = 21
  object Tool_Panel: TPanel
    Left = 0
    Top = 0
    Width = 1040
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object Start_Button: TButton
      Left = 12
      Top = 10
      Width = 170
      Height = 36
      Caption = 'Start (F9)'
      TabOrder = 0
      OnClick = Start_ButtonClick
    end
    object Stop_Button: TButton
      Left = 194
      Top = 10
      Width = 170
      Height = 36
      Caption = 'Stop (F10)'
      TabOrder = 1
      OnClick = Stop_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 420
      Top = 18
      Width = 608
      Height = 21
      Alignment = taRightJustify
      Caption = 'engine runs in a TCompute worker; Stop sets AbortRequested'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 621
    Width = 1040
    Height = 19
    Panels = <
      item
        Width = 320
      end
      item
        Width = 320
      end
      item
        Width = 160
      end>
  end
  object Output_Group: TGroupBox
    Left = 0
    Top = 56
    Width = 1040
    Height = 565
    Align = alClient
    Caption = ' output '
    TabOrder = 1
    object Output_Memo: TMemo
      Left = 4
      Top = 25
      Width = 1032
      Height = 536
      Align = alClient
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -16
      Font.Name = 'Consolas'
      Font.Style = []
      ParentFont = False
      ScrollBars = ssBoth
      TabOrder = 0
      WordWrap = False
    end
  end
  object Ui_Timer: TTimer
    Interval = 40
    OnTimer = Ui_TimerTimer
    Left = 720
    Top = 8
  end
end
