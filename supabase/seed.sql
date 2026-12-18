-- Candidate dictionaries only. These records are not automatically attached to any product.

insert into public.file_category_definitions (code, sort_order, is_active, is_public)
values
  ('datasheet', 10, true, true),
  ('user_manual', 20, true, true),
  ('touchstone', 30, true, true),
  ('tdr_data', 40, true, true),
  ('deembedding_model', 50, true, true),
  ('fixture_characterization', 60, true, true),
  ('test_report', 70, true, true),
  ('test_plot', 80, true, true),
  ('raw_measurement', 90, true, true),
  ('mechanical_drawing', 100, true, true),
  ('other', 999, true, true)
on conflict (code) do nothing;

insert into public.file_category_translations (file_category_id, locale, label, description)
select fcd.id, x.locale, x.label, x.description
from public.file_category_definitions fcd
join (values
  ('datasheet','zh-CN','产品规格书','产品规格与主要参数'), ('datasheet','en','Datasheet','Product specifications and key parameters'),
  ('user_manual','zh-CN','使用说明书','产品使用和操作说明'), ('user_manual','en','User Manual','Product usage and operation instructions'),
  ('touchstone','zh-CN','Touchstone / S 参数','S 参数网络数据文件'), ('touchstone','en','Touchstone / S-parameters','S-parameter network data files'),
  ('tdr_data','zh-CN','TDR 数据','TDR 时域测量数据'), ('tdr_data','en','TDR Data','Time-domain reflectometry data'),
  ('deembedding_model','zh-CN','去嵌入模型','用于特定测量流程的去嵌入模型或文件'), ('deembedding_model','en','De-embedding Model','De-embedding model or file for a defined measurement workflow'),
  ('fixture_characterization','zh-CN','夹具表征数据','夹具表征及相关参数数据'), ('fixture_characterization','en','Fixture Characterization Data','Fixture characterization data'),
  ('test_report','zh-CN','测试报告','正式测试报告'), ('test_report','en','Test Report','Formal test report'),
  ('test_plot','zh-CN','测试曲线图','测试结果曲线或图像'), ('test_plot','en','Test Plot','Measurement plots and figures'),
  ('raw_measurement','zh-CN','原始测量数据','未经处理的原始测量文件'), ('raw_measurement','en','Raw Measurement Data','Unprocessed measurement files'),
  ('mechanical_drawing','zh-CN','机械尺寸图','机械结构和尺寸图纸'), ('mechanical_drawing','en','Mechanical Drawing','Mechanical design and dimension drawings'),
  ('other','zh-CN','其他资料','其他技术文件'), ('other','en','Other Resources','Other technical resources')
) as x(code, locale, label, description) on x.code = fcd.code
on conflict (file_category_id, locale) do nothing;

insert into public.metric_definitions (code, metric_group, metric_kind, default_unit, unit_dimension, measurement_method, formula_note, sign_convention, display_precision, sort_order)
values
  ('insertion_loss', 'transmission', 'curve', 'dB', 'decibel', 'S21', 'Record the exact definition and whether the displayed value is S21 dB or positive insertion-loss magnitude.', 'Do not infer sign convention; record the instrument/software convention per test.', 2, 10),
  ('return_loss', 'reflection', 'curve', 'dB', 'decibel', 'S11', 'Record the exact return-loss definition used by the test workflow.', 'Do not infer sign convention; record the instrument/software convention per test.', 2, 20),
  ('vswr', 'reflection', 'scalar', null, 'ratio', 'Derived from reflection coefficient', 'Record the calculation convention and frequency point/range.', null, 2, 30),
  ('bandwidth', 'transmission', 'range', 'GHz', 'frequency', null, 'Define the pass/fail threshold used to determine bandwidth.', null, 3, 40),
  ('phase', 'transmission', 'curve', 'degree', 'angle', 'S-parameter phase', 'Record unwrap/reference convention if relevant.', null, 2, 50),
  ('group_delay', 'delay', 'curve', 'ps', 'time', 'S-parameter group delay', 'Record the phase derivative and smoothing settings if applicable.', null, 2, 60),
  ('crosstalk', 'crosstalk', 'curve', 'dB', 'decibel', 'NEXT/FEXT S-parameter definition', 'Record aggressor/victim ports and NEXT/FEXT definition.', 'Record sign convention.', 2, 70),
  ('characteristic_impedance', 'time_domain', 'curve', 'ohm', 'impedance', 'TDR', 'Record target impedance and TDR setup.', null, 1, 80),
  ('impedance_deviation', 'time_domain', 'range', 'ohm', 'impedance', 'TDR', 'Record the reference impedance and deviation calculation.', null, 2, 90),
  ('impedance_discontinuity_location', 'time_domain', 'scalar', 'mm', 'length', 'TDR', 'Record velocity factor or propagation velocity used for time-to-distance conversion.', null, 2, 100),
  ('differential_insertion_loss', 'transmission', 'curve', 'dB', 'decibel', 'Sdd21', 'Record differential port mapping and sign convention.', 'Do not infer sign convention.', 2, 110),
  ('differential_return_loss', 'reflection', 'curve', 'dB', 'decibel', 'Sdd11', 'Record differential port mapping and return-loss definition.', 'Do not infer sign convention.', 2, 120),
  ('mode_conversion', 'mode_conversion', 'curve', 'dB', 'decibel', 'Sdc/Scd parameter definition', 'Record mixed-mode port mapping and parameter definition.', null, 2, 130),
  ('propagation_delay', 'delay', 'scalar', 'ps', 'time', 'Time-domain or phase-based measurement', 'Record the measurement method and reference plane.', null, 2, 140),
  ('skew', 'delay', 'scalar', 'ps', 'time', 'Differential pair timing comparison', 'Record the pair and calculation convention.', null, 2, 150),
  ('repeatability', 'reliability', 'scalar', null, 'custom', 'Repeated measurement', 'Record number of repeats and statistical definition.', null, 2, 160)
on conflict (code) do nothing;

insert into public.metric_definition_translations (metric_definition_id, locale, label, description)
select md.id, x.locale, x.label, x.description
from public.metric_definitions md
join (values
  ('insertion_loss','zh-CN','插入损耗','通常由 S21 表征；必须注明符号/幅值约定。'), ('insertion_loss','en','Insertion Loss','Usually characterized by S21; state sign/magnitude convention.'),
  ('return_loss','zh-CN','回波损耗','通常由 S11 表征；必须注明定义约定。'), ('return_loss','en','Return Loss','Usually characterized by S11; state the definition convention.'),
  ('vswr','zh-CN','电压驻波比','无量纲指标。'), ('vswr','en','VSWR','Dimensionless metric.'),
  ('bandwidth','zh-CN','带宽','需要说明判定阈值。'), ('bandwidth','en','Bandwidth','State the threshold used for bandwidth determination.'),
  ('phase','zh-CN','相位','需要说明参考和展开约定。'), ('phase','en','Phase','State reference and unwrap convention.'),
  ('group_delay','zh-CN','群时延','需要说明计算及平滑设置。'), ('group_delay','en','Group Delay','State calculation and smoothing settings.'),
  ('crosstalk','zh-CN','串扰','需说明 NEXT/FEXT 和端口定义。'), ('crosstalk','en','Crosstalk','State NEXT/FEXT and port definitions.'),
  ('characteristic_impedance','zh-CN','特性阻抗','TDR 阻抗曲线或特征值。'), ('characteristic_impedance','en','Characteristic Impedance','TDR impedance profile or characteristic value.'),
  ('impedance_deviation','zh-CN','阻抗偏差','需说明参考阻抗和偏差计算方法。'), ('impedance_deviation','en','Impedance Deviation','State reference impedance and calculation.'),
  ('impedance_discontinuity_location','zh-CN','阻抗不连续位置','需说明时间到距离换算条件。'), ('impedance_discontinuity_location','en','Impedance Discontinuity Location','State time-to-distance conversion conditions.'),
  ('differential_insertion_loss','zh-CN','差分插入损耗','通常由 Sdd21 表征。'), ('differential_insertion_loss','en','Differential Insertion Loss','Usually characterized by Sdd21.'),
  ('differential_return_loss','zh-CN','差分回波损耗','通常由 Sdd11 表征。'), ('differential_return_loss','en','Differential Return Loss','Usually characterized by Sdd11.'),
  ('mode_conversion','zh-CN','模式转换','需说明混合模端口映射和参数定义。'), ('mode_conversion','en','Mode Conversion','State mixed-mode port mapping and parameter definition.'),
  ('propagation_delay','zh-CN','传播延迟','需说明测量方法和参考平面。'), ('propagation_delay','en','Propagation Delay','State measurement method and reference plane.'),
  ('skew','zh-CN','时延偏斜','需说明比较对象和计算约定。'), ('skew','en','Skew','State compared paths and calculation convention.'),
  ('repeatability','zh-CN','重复性','需说明重复次数和统计口径。'), ('repeatability','en','Repeatability','State repeat count and statistical definition.')
) as x(code, locale, label, description) on x.code = md.code
on conflict (metric_definition_id, locale) do nothing;
