#!/bin/bash
# 检查配置文件是否存在


# --------------------- 用户需修改的变量区域 ---------------------
FASTQ_ROOT_DIR="/home/zlims/Desktop/rawdata/YHS/HIV_HBV_GQY/LXL/01.RawData/"
CELLRANGER="/home/zlims/Desktop/rawdata/software/cellranger-9.0.1/cellranger"
CONFIG_FILE="sample_pairs.config"  # 样本配对的配置文件
LANE="1|2|3|4|5|6|7|8"
if [ ! -f "$CONFIG_FILE" ]; then
    echo "[ERROR] 配置文件不存在: $CONFIG_FILE" >&2
    echo "请创建包含样本配对的配置文件，格式如下："
    echo "gem_sample1,tcr_sample1"
    echo "gem_sample2,tcr_sample2"
    exit 1
fi

# 初始化样本数组
declare -a GEM_SAMPLES=()
declare -a TCR_SAMPLES=()

# 从配置文件读取样本配对
while IFS=',' read -r gem_sample tcr_sample; do
    # 跳过空行和注释行
    [[ -z "$gem_sample" || "$gem_sample" == \#* ]] && continue
    
    GEM_SAMPLES+=("$gem_sample")
    TCR_SAMPLES+=("$tcr_sample")
    
    echo "加载样本对: GEM=$gem_sample, TCR=$tcr_sample"
done < "$CONFIG_FILE"

# 检查样本配对数量是否一致
if [ ${#GEM_SAMPLES[@]} -ne ${#TCR_SAMPLES[@]} ]; then
    echo "[ERROR] GEM和TCR样本数量不匹配！" >&2
    exit 1
fi

if [ ${#GEM_SAMPLES[@]} -eq 0 ]; then
    echo "[ERROR] 未加载有效样本对！" >&2
    exit 1
fi

echo ""
echo "===== 数组内容 ====="

echo "GEM_SAMPLES 数组:"
for i in "${!GEM_SAMPLES[@]}"; do
    echo "  [$i]: ${GEM_SAMPLES[$i]}"
done

echo ""
echo "TCR_SAMPLES 数组:"
for i in "${!TCR_SAMPLES[@]}"; do
    echo "  [$i]: ${TCR_SAMPLES[$i]}"
done

# 参考基因组路径
declare -A REFERENCE_MAP=(
    ["gene-expression"]="/data/storeData/ztron/rawdata/biosoft/miniconda3/cellrange/refdata-gex-GRCh38-2024-A"
    ["vdj"]="/data/storeData/ztron/rawdata/biosoft/miniconda3/cellrange/cellranger-vdj/refdata-cellranger-vdj-GRCh38-alts-ensembl-5.0.0"
)

# ------------------------------------------------------------

# ==================== 主逻辑 ====================
# 检查样本配对数量是否一致
if [ ${#GEM_SAMPLES[@]} -ne ${#TCR_SAMPLES[@]} ]; then
    echo "[ERROR] GEM和TCR样本数量不匹配！" >&2
    exit 1
fi

# 遍历所有配对样本
for i in "${!GEM_SAMPLES[@]}"; do
    gem_sample="${GEM_SAMPLES[$i]}"
    tcr_sample="${TCR_SAMPLES[$i]}"

    # ==================== 生成配置文件 ====================
    OUTPUT_CSV="${gem_sample}_config.csv"
    
    # 创建配置文件头部
    cat > "$OUTPUT_CSV" << EOF
[gene-expression]
reference,${REFERENCE_MAP["gene-expression"]}
create-bam,true

[vdj]
reference,${REFERENCE_MAP["vdj"]}

[libraries]
fastq_id,fastqs,lanes,feature_types
EOF

    # 函数：查找样本目录并写入配置
    process_sample() {
        local sample_id="$1"
        local feature_type="$2"
        local lanes="$3"
        
        # 查找样本目录
        sample_dir=$(find "$FASTQ_ROOT_DIR" -mindepth 2 -maxdepth 4 -type f -name "*${sample_id}*.fastq.gz" -printf "%h\n" | sort | uniq 2>/dev/null)
        
        if [ -z "$sample_dir" ]; then
            echo "[ERROR] FASTQ目录不存在: ${sample_id}" >&2
            exit 1
        fi
        
        # 写入配置
        echo "${sample_id},${sample_dir},${lanes},${feature_type}" >> "$OUTPUT_CSV"
    }

    # 处理单细胞样本（Gene Expression）
    process_sample "$gem_sample" "Gene Expression" "$LANE"
    # 处理TCR样本（VDJ-T）
    process_sample "$tcr_sample" "VDJ-T" "$LANE"
    echo "配置文件已生成: $OUTPUT_CSV"

    # ==================== 运行Cell Ranger ====================
    echo "启动分析任务TCR+single_cell: $gem_sample"
    $CELLRANGER multi \
        --id="$gem_sample" \
        --csv="$OUTPUT_CSV" || {
        echo "[ERROR] 分析任务失败TCR+单细胞: $gem_sample" >&2
        exit 1
    }
done

echo "所有配对分析完成"


