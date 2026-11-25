package br.gov.serpro.rtc.api.classificacaosimples;

import static org.springframework.http.MediaType.APPLICATION_JSON_VALUE;

import java.time.LocalDate;
import java.util.HashSet;
import java.util.List;
import java.util.function.Predicate;

import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import br.gov.serpro.rtc.domain.model.enumeration.SiglasDFeEnum;
import br.gov.serpro.rtc.domain.service.NomenclaturaService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;

/**
 * Endpoint auxiliar (uso interno da empresa) que lista os códigos de
 * Classificação Tributária (cClassTrib) vigentes numa data, para alimentar a
 * seleção na tela da calculadora. Somente leitura, direto do banco SQLite.
 *
 * <p>Segue as mesmas regras de {@code ClassificacaoTributariaSimplesRepository}:
 * só o grupo da CBS (tributo 2), vigência pela data e, quando {@code tpDoc} é
 * informado, só os códigos com vínculo vigente com aquele documento fiscal.
 */
@RestController
@RequiredArgsConstructor
@RequestMapping("calculadora/simples-nacional/classificacoes")
@Tag(name = "Classificações Tributárias (uso interno)")
public class ClassificacaoSimplesController {

    private static final String SQL = """
            SELECT ct.CLTR_CD AS codigo,
                   ct.CLTR_DESCRICAO AS descricao,
                   ct.CLTR_TPRBSN AS tpRBSN,
                   (SELECT t.TRBS_DESCRICAO
                      FROM TIPO_RECEITA_BRUTA_SIMPLES_NACIONAL t
                     WHERE t.TRBS_CD = ct.CLTR_TPRBSN
                       AND :data BETWEEN t.TRBS_INICIO_VIGENCIA AND COALESCE(t.TRBS_FIM_VIGENCIA, :data)
                     LIMIT 1) AS tpRBSNDescricao
              FROM CLASSIFICACAO_TRIBUTARIA ct
             WHERE :data BETWEEN ct.CLTR_INICIO_VIGENCIA AND COALESCE(ct.CLTR_FIM_VIGENCIA, :data)
               AND ct.CLTR_SITR_ID IN (SELECT tst.TRST_SITR_ID
                                         FROM TRIBUTO_SITUACAO_TRIBUTARIA tst
                                        WHERE tst.TRST_TBTO_ID = 2)
               AND (:tpDoc IS NULL OR EXISTS (
                    SELECT 1
                      FROM TIPO_DFE_CLASSIFICACAO tdcl
                      JOIN TIPO_DFE td ON td.TPDF_ID = tdcl.TDCL_TPDF_ID
                     WHERE tdcl.TDCL_CLTR_ID = ct.CLTR_ID
                       AND td.TPDF_TIPO = :tpDoc
                       AND :data BETWEEN tdcl.TDCL_INICIO_VIGENCIA AND COALESCE(tdcl.TDCL_FIM_VIGENCIA, :data)
                       AND :data BETWEEN td.TPDF_INICIO_VIGENCIA AND COALESCE(td.TPDF_FIM_VIGENCIA, :data)))
             ORDER BY ct.CLTR_CD, ct.CLTR_INICIO_VIGENCIA DESC
            """;

    private static final String SQL_SIGLA_DFE = """
            SELECT td.TPDF_SIGLA
              FROM TIPO_DFE td
             WHERE td.TPDF_TIPO = :tpDoc
               AND :data BETWEEN td.TPDF_INICIO_VIGENCIA AND COALESCE(td.TPDF_FIM_VIGENCIA, :data)
             LIMIT 1
            """;

    private final NamedParameterJdbcTemplate jdbcTemplate;
    private final NomenclaturaService nomenclaturaService;

    /**
     * @param nomenclatura nomenclatura que o cálculo exige do item neste documento, pela mesma regra
     *        da validação ({@link NomenclaturaService#determinarNomenclatura}): NCM, NBS, MISTO,
     *        EXCECAO_NCM, EXCECAO_NBS ou SEM. Só é preenchida quando {@code tpDoc} é informado.
     */
    public record ClassificacaoSimples(String codigo, String descricao, Integer tpRBSN, String tpRBSNDescricao,
            String nomenclatura) {

        ClassificacaoSimples comNomenclatura(String valor) {
            return new ClassificacaoSimples(codigo, descricao, tpRBSN, tpRBSNDescricao, valor);
        }
    }

    @Operation(summary = "Listar cClassTrib (grupo da CBS) vigentes na data")
    @GetMapping(produces = APPLICATION_JSON_VALUE)
    public List<ClassificacaoSimples> listar(
            @Parameter(description = "Data de referência (YYYY-MM-DD)", example = "2027-01-01")
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate data,
            @Parameter(description = "Tipo do documento fiscal (55, 65...). Opcional: filtra os códigos admitidos no documento", example = "55")
            @RequestParam(required = false) Integer tpDoc) {
        var params = new MapSqlParameterSource()
                .addValue("data", data.toString())
                .addValue("tpDoc", tpDoc);
        List<ClassificacaoSimples> linhas = jdbcTemplate.query(SQL, params,
                (rs, i) -> new ClassificacaoSimples(
                        rs.getString("codigo"),
                        rs.getString("descricao"),
                        rs.getObject("tpRBSN") == null ? null : rs.getInt("tpRBSN"),
                        rs.getString("tpRBSNDescricao"),
                        null));
        String siglaDfe = tpDoc == null ? null : buscarSiglaDfe(params);
        // Mais de uma vigência do mesmo código na data: fica a mais recente (como no cálculo).
        return linhas.stream()
                .filter(distinctByCodigo())
                .map(c -> siglaDfe == null ? c : c.comNomenclatura(nomenclatura(siglaDfe, c.codigo(), data)))
                .toList();
    }

    private String buscarSiglaDfe(MapSqlParameterSource params) {
        List<String> siglas = jdbcTemplate.queryForList(SQL_SIGLA_DFE, params, String.class);
        if (siglas.isEmpty() || !SiglasDFeEnum.contemSiglaNormalizada(siglas.get(0))) {
            return null;
        }
        return SiglasDFeEnum.getPorSiglaNormalizada(siglas.get(0)).getChaveNormalizada();
    }

    /** A lista é só ajuda para a tela: se a regra não puder ser determinada, o campo fica nulo. */
    private String nomenclatura(String siglaDfe, String cClassTrib, LocalDate data) {
        try {
            return nomenclaturaService.determinarNomenclatura(siglaDfe, cClassTrib, data);
        } catch (RuntimeException e) {
            return null;
        }
    }

    private static Predicate<ClassificacaoSimples> distinctByCodigo() {
        var vistos = new HashSet<String>();
        return c -> vistos.add(c.codigo());
    }
}
